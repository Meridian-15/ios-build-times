#!/usr/bin/env bash
# bench.sh
# Benchmarks real open-source iOS projects (clean build, 1-file incremental
# build, and unit tests on the iOS Simulator) on any Apple Silicon or Intel Mac.
# Runs unchanged on a dedicated Mac mini M6 and on GitHub-hosted macOS runners.
#
# Requirements: macOS, Xcode (with an iOS Simulator runtime), git, /usr/bin/ruby.
# No sudo, no Apple account, no CocoaPods, no Homebrew packages required.
#
# Environment variables (all optional):
#   WORK_DIR=...          Working directory (default: mktemp dir, removed on EXIT unless KEEP_WORK=1)
#   OUT_DIR=...           Output directory for CSV, markdown, machine info, and logs (default: ./bench-results)
#   RUNS=3                Measured iterations per project (default: 3; median is reported)
#   PROJECTS=...          Comma-separated subset of: kingfisher,cocoalumberjack,netnewswire
#   BENCH_XCODE=...       Preferred Xcode version prefix (default: 27.3 if installed, else active Xcode)
#   RUNNER_LABEL=...      Label written to CSV/summary (default: auto-detected)
#   KEEP_WORK=0           Set to 1 to keep cloned repos and DerivedData after exit
#   STRICT=0              Set to 1 to exit non-zero if any project fails

set -uo pipefail

RUNS="${RUNS:-3}"
PROJECTS="${PROJECTS:-kingfisher,cocoalumberjack,netnewswire}"
BENCH_XCODE="${BENCH_XCODE:-}"
OUT_DIR="${OUT_DIR:-$(pwd)/bench-results}"
KEEP_WORK="${KEEP_WORK:-0}"
STRICT="${STRICT:-0}"

if [ -n "${WORK_DIR:-}" ]; then
  OWN_WORK_DIR=0
  mkdir -p "$WORK_DIR"
else
  OWN_WORK_DIR=1
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ios-build-times.XXXXXX")"
fi

mkdir -p "$OUT_DIR/logs"

BOOTED_BY_US=0
SIM_UDID=""
SIM_NAME=""
SIM_RUNTIME=""

cleanup() {
  local rc=$?
  # Stop any xcodebuild children started inside our WORK_DIR
  pkill -f "$WORK_DIR" >/dev/null 2>&1 || true
  if [ "$BOOTED_BY_US" -eq 1 ] && [ -n "$SIM_UDID" ]; then
    xcrun simctl shutdown "$SIM_UDID" >/dev/null 2>&1 || true
  fi
  if [ "$KEEP_WORK" != "1" ]; then
    if [ "$OWN_WORK_DIR" -eq 1 ]; then
      rm -rf "$WORK_DIR" >/dev/null 2>&1 || true
    else
      rm -rf "$WORK_DIR/repos" "$WORK_DIR/derived" "$WORK_DIR/pkg-cache" >/dev/null 2>&1 || true
    fi
  fi
  exit "$rc"
}
trap cleanup EXIT INT TERM

now_sec() {
  /usr/bin/ruby -e 'printf "%.3f\n", Process.clock_gettime(Process::CLOCK_MONOTONIC)'
}

elapsed_sec() {
  awk -v s="$1" -v e="$2" 'BEGIN { printf "%.2f", (e - s) }'
}

# Select Xcode without sudo using DEVELOPER_DIR.
# If BENCH_XCODE is set (e.g. "27.3"), prefer that installed Xcode.
# Otherwise, if /Applications/Xcode_27.3.app exists (e.g. on GitHub's xcode-27
# runner where 27.1 is default), pick 27.3 so both sides match Xcode 27.3.
select_xcode() {
  local want="${BENCH_XCODE:-27.3}"
  local current_ver
  current_ver="$(xcodebuild -version 2>/dev/null | awk 'NR==1{print $2}')"

  if [ "$current_ver" = "$want" ]; then
    return 0
  fi

  local candidate=""
  for path in \
    "/Applications/Xcode_${want}.app/Contents/Developer" \
    "/Applications/Xcode_${want}.0.app/Contents/Developer" \
    "/Applications/Xcode_${want}_Release_Candidate.app/Contents/Developer" \
    "/Applications/Xcode.app/Contents/Developer"; do
    if [ -d "$path" ]; then
      local v
      v="$(DEVELOPER_DIR="$path" xcodebuild -version 2>/dev/null | awk 'NR==1{print $2}')"
      if [ "$v" = "$want" ]; then
        candidate="$path"
        break
      fi
    fi
  done

  if [ -n "$candidate" ]; then
    export DEVELOPER_DIR="$candidate"
  elif [ -n "$BENCH_XCODE" ]; then
    echo "NOTE: Requested Xcode ${BENCH_XCODE} not found; using active Xcode ${current_ver:-unknown}." >&2
  fi
}

free_mem_mb() {
  vm_stat 2>/dev/null | awk '
    /page size of/ {
      for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/) { ps = $i; break }
    }
    /Pages free:/        { gsub(/\./, "", $3); free = $3 }
    /Pages inactive:/    { gsub(/\./, "", $3); inact = $3 }
    /Pages speculative:/ { gsub(/\./, "", $3); spec = $3 }
    END {
      if (ps == 0) ps = 16384
      printf "%d", ((free + inact + spec) * ps) / (1024 * 1024)
    }'
}

detect_machine() {
  CHIP="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || true)"
  if [ -z "$CHIP" ]; then
    CHIP="$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Chip|Processor Name/{print $2; exit}')"
  fi
  CHIP="${CHIP:-unknown}"
  CORES="$(sysctl -n hw.ncpu 2>/dev/null || echo 0)"
  MEM_BYTES="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
  MEM_GB="$(awk -v b="$MEM_BYTES" 'BEGIN { printf "%.0f", b / (1024*1024*1024) }')"
  FREE_MEM_START_MB="$(free_mem_mb)"
  MACOS_VER="$(sw_vers -productVersion 2>/dev/null || echo unknown)"
  MACOS_BUILD="$(sw_vers -buildVersion 2>/dev/null || echo unknown)"
  XCODE_VER="$(xcodebuild -version 2>/dev/null | awk 'NR==1{print $2}')"
  XCODE_BUILD="$(xcodebuild -version 2>/dev/null | awk 'NR==2{print $3}')"
  XCODE_PATH="$(xcode-select -p 2>/dev/null || echo "${DEVELOPER_DIR:-unknown}")"
  if [ -n "${DEVELOPER_DIR:-}" ]; then
    XCODE_PATH="$DEVELOPER_DIR"
  fi
  FREE_DISK_GB="$(df -g "$WORK_DIR" 2>/dev/null | awk 'NR==2{print $4}')"
  IS_VM="$(sysctl -n kern.hv_vmm_present 2>/dev/null || echo 0)"

  if [ -z "${RUNNER_LABEL:-}" ]; then
    if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
      RUNNER_LABEL="github-${ImageOS:-macos}-${CORES}c"
    else
      RUNNER_LABEL="$(printf '%s' "$CHIP" | tr ' ' '-' | tr '[:upper:]' '[:lower:]')-${CORES}c-${MEM_GB}gb"
    fi
  fi
}

pick_simulator() {
  local info
  info="$(xcrun simctl list devices available --json | /usr/bin/ruby -rjson -e '
    data = JSON.parse(STDIN.read)
    devices_map = data["devices"] || {}
    ios_runtimes = devices_map.keys.select { |k| k.include?("SimRuntime.iOS-") }
    # Sort runtimes numerically descending (e.g. iOS-27-3 > iOS-27-2 > iOS-26-5)
    ios_runtimes.sort_by! do |k|
      ver = k.split("SimRuntime.iOS-").last
      ver.split("-").map(&:to_i)
    end
    ios_runtimes.reverse!

    chosen = nil
    ios_runtimes.each do |rt|
      iphones = (devices_map[rt] || []).select { |d| d["isAvailable"] && d["name"].to_s.start_with?("iPhone") }
      next if iphones.empty?
      preferred = iphones.find { |d| d["name"] =~ /\AiPhone (18|17|16)( Pro)?\z/ } || iphones.first
      chosen = [preferred["udid"], preferred["name"], rt.split("SimRuntime.").last.tr("-", ".")]
      break
    end
    if chosen
      puts chosen.join("|")
    else
      exit 1
    end
  ')" || {
    echo "ERROR: No available iOS Simulator found." >&2
    xcrun simctl list devices available >&2 || true
    exit 1
  }

  SIM_UDID="$(printf '%s' "$info" | cut -d'|' -f1)"
  SIM_NAME="$(printf '%s' "$info" | cut -d'|' -f2)"
  SIM_RUNTIME="$(printf '%s' "$info" | cut -d'|' -f3)"
  SIM_DEST="platform=iOS Simulator,id=${SIM_UDID}"

  # Boot the simulator before the clock starts so run 1 does not include cold boot noise.
  local state
  state="$(xcrun simctl list devices available --json | /usr/bin/ruby -rjson -e '
    udid = ARGV[0]
    JSON.parse(STDIN.read)["devices"].each_value do |arr|
      d = arr.find { |x| x["udid"] == udid }
      if d
        puts d["state"]
        exit 0
      end
    end
  ' "$SIM_UDID")"

  if [ "$state" != "Booted" ]; then
    echo "Booting simulator ${SIM_NAME} (${SIM_RUNTIME}, ${SIM_UDID}) before timing..."
    xcrun simctl boot "$SIM_UDID" >/dev/null 2>&1 || true
    xcrun simctl bootstatus "$SIM_UDID" -b
    BOOTED_BY_US=1
  else
    echo "Using already-booted simulator ${SIM_NAME} (${SIM_RUNTIME}, ${SIM_UDID})."
  fi
}

# Pinned project metadata:
#   id | repo | commit | license | description | edit_file
project_meta() {
  case "$1" in
    kingfisher)
      echo "kingfisher|https://github.com/onevcat/Kingfisher.git|4f9de01bf1f94b9128f5728bef0de6752c4194a9|MIT|Swift image library (zero external deps)|Sources/General/Kingfisher.swift"
      ;;
    cocoalumberjack)
      echo "cocoalumberjack|https://github.com/CocoaLumberjack/CocoaLumberjack.git|c2854577b6ad72dd81a322258189f484ba3e583d|BSD-3-Clause|ObjC and Swift logging framework (zero external deps)|Sources/CocoaLumberjackSwift/CocoaLumberjack.swift"
      ;;
    netnewswire)
      echo "netnewswire|https://github.com/Ranchero-Software/NetNewsWire.git|0c77501b1874009336b43cb6e473f0efea04eb6f|MIT|Full iOS RSS app (18 local Swift packages + 4 SPM deps)|iOS/AppDelegate.swift"
      ;;
    *)
      echo "ERROR: Unknown project '$1'" >&2
      return 1
      ;;
  esac
}

clone_pinned() {
  local id="$1" url="$2" sha="$3" dest="$4"
  rm -rf "$dest"
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin "$url"
  git -C "$dest" fetch --depth 1 -q origin "$sha"
  git -C "$dest" checkout -q FETCH_HEAD
}

prepare_project() {
  local id="$1" dir="$2" pkg_cache="$3" log="$4"
  case "$id" in
    kingfisher)
      # Zero external dependencies; nothing to resolve.
      return 0
      ;;
    cocoalumberjack)
      # Zero external dependencies; nothing to resolve.
      return 0
      ;;
    netnewswire)
      (
        cd "$dir"
        PROJECT_DIR="$dir" ./buildscripts/updateSecrets.sh
        xcodebuild -resolvePackageDependencies \
          -project NetNewsWire.xcodeproj \
          -scheme NetNewsWire-iOS \
          -clonedSourcePackagesDirPath "$pkg_cache"
      ) >"$log" 2>&1
      ;;
  esac
}

apply_small_edit() {
  local dir="$1" rel_file="$2" run_num="$3"
  local full="$dir/$rel_file"
  # Remove any prior benchmark marker line, then append a compiled internal constant
  # whose literal value changes each run so Swift actually recompiles and relinks.
  /usr/bin/ruby -e '
    path, run_num = ARGV
    lines = File.readlines(path).reject { |l| l.include?("_roomierBenchMarker") }
    lines << "\ninternal let _roomierBenchMarker = \"bench-run-#{run_num}\"\n"
    File.write(path, lines.join)
  ' "$full" "$run_num"
}

restore_edit() {
  local dir="$1" rel_file="$2"
  git -C "$dir" checkout -q -- "$rel_file"
}

# With BENCH_TRACE=1, every line of a build log starts with the second it came. Without it, the log is written as it is.
stamp() {
  if [ "${BENCH_TRACE:-0}" = "1" ]; then
    perl -MTime::HiRes=time -ne 'BEGIN { $| = 1; $t = time } printf "%.2f\t%s", time - $t, $_'
  else
    cat
  fi
}

run_xcode_phase() {
  local id="$1" phase="$2" dir="$3" dd="$4" pkg_cache="$5" log="$6"
  local action="build-for-testing"
  local extra_flags=""
  if [ "$phase" = "unit_tests" ]; then
    action="test-without-building"
    extra_flags="-collect-test-diagnostics never"
  fi

  case "$id" in
    kingfisher)
      (
        cd "$dir"
        # shellcheck disable=SC2086
        xcodebuild \
          -project Kingfisher.xcodeproj \
          -scheme Kingfisher \
          -destination "$SIM_DEST" \
          -derivedDataPath "$dd" \
          $extra_flags \
          CODE_SIGNING_ALLOWED=NO \
          COMPILER_INDEX_STORE_ENABLE=NO \
          "$action"
      ) 2>&1 | stamp >"$log"
      ;;
    cocoalumberjack)
      (
        cd "$dir"
        # shellcheck disable=SC2086
        xcodebuild \
          -project Tests/Tests.xcodeproj \
          -scheme "Swift Tests" \
          -destination "$SIM_DEST" \
          -derivedDataPath "$dd" \
          $extra_flags \
          CODE_SIGNING_ALLOWED=NO \
          COMPILER_INDEX_STORE_ENABLE=NO \
          "$action"
      ) 2>&1 | stamp >"$log"
      ;;
    netnewswire)
      (
        cd "$dir"
        # shellcheck disable=SC2086
        xcodebuild \
          -project NetNewsWire.xcodeproj \
          -scheme NetNewsWire-iOS \
          -testPlan NetNewsWire-iOS \
          -xcconfig .github/ios-ci-no-signing.xcconfig \
          -destination "$SIM_DEST" \
          -derivedDataPath "$dd" \
          -clonedSourcePackagesDirPath "$pkg_cache" \
          $extra_flags \
          'OTHER_SWIFT_FLAGS=$(inherited) -DDEBUG -DSKIP_APP_GROUP_ACCESS' \
          COMPILER_INDEX_STORE_ENABLE=NO \
          "$action"
      ) 2>&1 | stamp >"$log"
      ;;
  esac
}

csv_escape() {
  local s="$1"
  s="$(printf '%s' "$s" | sed 's/"/""/g')"
  printf '"%s"' "$s"
}

append_csv_row() {
  local project="$1" sha="$2" phase="$3" run_num="$4" seconds="$5" status="$6" free_mb="$7"
  {
    csv_escape "$TIMESTAMP_UTC"; printf ','
    csv_escape "$RUNNER_LABEL"; printf ','
    csv_escape "$CHIP"; printf ','
    printf '%s,%s,' "$CORES" "$MEM_GB"
    csv_escape "${MACOS_VER} (${MACOS_BUILD})"; printf ','
    csv_escape "${XCODE_VER} (${XCODE_BUILD})"; printf ','
    csv_escape "${SIM_NAME} (${SIM_RUNTIME})"; printf ','
    csv_escape "$project"; printf ','
    csv_escape "$sha"; printf ','
    csv_escape "$phase"; printf ','
    printf '%s,%s,%s,%s\n' "$run_num" "$seconds" "$status" "$free_mb"
  } >> "$RESULTS_CSV"
}

write_summary() {
  /usr/bin/ruby -rcsv -e '
    results_csv, summary_csv, summary_md = ARGV
    rows = CSV.read(results_csv, headers: true)
    if rows.empty?
      File.write(summary_md, "No benchmark rows recorded.\n")
      exit 0
    end

    groups = {}
    order = []
    rows.each do |r|
      key = [r["project"], r["phase"]]
      unless groups.key?(key)
        groups[key] = []
        order << key
      end
      groups[key] << r
    end

    summary_rows = []
    order.each do |project, phase|
      list = groups[[project, phase]]
      ok = list.select { |r| r["status"] == "ok" }.map { |r| r["seconds"].to_f }.sort
      if ok.empty?
        summary_rows << {
          project: project, phase: phase, runs_ok: 0, runs_total: list.length,
          median: "FAIL", min: "FAIL", max: "FAIL", all: list.map { |r| r["status"] }.join(";")
        }
      else
        mid = ok.length / 2
        median = ok.length.odd? ? ok[mid] : ((ok[mid - 1] + ok[mid]) / 2.0)
        summary_rows << {
          project: project, phase: phase, runs_ok: ok.length, runs_total: list.length,
          median: format("%.2f", median),
          min: format("%.2f", ok.first),
          max: format("%.2f", ok.last),
          all: ok.map { |v| format("%.2f", v) }.join(";")
        }
      end
    end

    CSV.open(summary_csv, "w") do |csv|
      csv << %w[runner_label chip cores mem_gb macos xcode simulator project phase runs_ok runs_total median_s min_s max_s values_s]
      first = rows.first
      summary_rows.each do |s|
        csv << [
          first["runner_label"], first["chip"], first["cores"], first["mem_gb"],
          first["macos"], first["xcode"], first["simulator"],
          s[:project], s[:phase], s[:runs_ok], s[:runs_total],
          s[:median], s[:min], s[:max], s[:all]
        ]
      end
    end

    first = rows.first
    File.open(summary_md, "w") do |f|
      f.puts "## iOS Build Benchmark: #{first["runner_label"]}"
      f.puts ""
      f.puts "- **Chip:** #{first["chip"]} (#{first["cores"]} cores, #{first["mem_gb"]} GB RAM)"
      f.puts "- **macOS:** #{first["macos"]}"
      f.puts "- **Xcode:** #{first["xcode"]}"
      f.puts "- **Simulator:** #{first["simulator"]}"
      f.puts "- **UTC timestamp:** #{first["timestamp_utc"]}"
      f.puts ""
      f.puts "| Project | Phase | Median (s) | Min (s) | Max (s) | Runs (ok/total) |"
      f.puts "| --- | --- | ---: | ---: | ---: | ---: |"
      summary_rows.each do |s|
        f.puts "| #{s[:project]} | #{s[:phase]} | #{s[:median]} | #{s[:min]} | #{s[:max]} | #{s[:runs_ok]}/#{s[:runs_total]} |"
      end
    end
  ' "$RESULTS_CSV" "$SUMMARY_CSV" "$SUMMARY_MD"
}

# --- Main ---

TIMESTAMP_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
select_xcode
detect_machine
pick_simulator

MACHINE_TXT="$OUT_DIR/machine.txt"
RESULTS_CSV="$OUT_DIR/results.csv"
SUMMARY_CSV="$OUT_DIR/summary.csv"
SUMMARY_MD="$OUT_DIR/summary.md"

cat > "$MACHINE_TXT" <<EOF
timestamp_utc=${TIMESTAMP_UTC}
runner_label=${RUNNER_LABEL}
chip=${CHIP}
cores=${CORES}
mem_gb=${MEM_GB}
free_mem_start_mb=${FREE_MEM_START_MB}
free_disk_gb=${FREE_DISK_GB}
macos=${MACOS_VER} (${MACOS_BUILD})
xcode=${XCODE_VER} (${XCODE_BUILD})
xcode_path=${XCODE_PATH}
simulator=${SIM_NAME} (${SIM_RUNTIME}, ${SIM_UDID})
is_vm=${IS_VM}
runs=${RUNS}
projects=${PROJECTS}
EOF

echo "=== iOS Build Benchmark ==="
cat "$MACHINE_TXT"
echo "==========================="

echo "timestamp_utc,runner_label,chip,cores,mem_gb,macos,xcode,simulator,project,commit,phase,run,seconds,status,free_mem_mb" > "$RESULTS_CSV"

TOTAL_T0="$(now_sec)"
PROJECTS_OK=0
PROJECTS_FAIL=0

IFS=',' read -r -a PROJECT_LIST <<< "$PROJECTS"
for raw_id in "${PROJECT_LIST[@]}"; do
  id="$(printf '%s' "$raw_id" | tr -d '[:space:]')"
  [ -z "$id" ] && continue

  meta="$(project_meta "$id")" || { PROJECTS_FAIL=$((PROJECTS_FAIL + 1)); continue; }
  repo_url="$(printf '%s' "$meta" | cut -d'|' -f2)"
  commit_sha="$(printf '%s' "$meta" | cut -d'|' -f3)"
  license_id="$(printf '%s' "$meta" | cut -d'|' -f4)"
  desc="$(printf '%s' "$meta" | cut -d'|' -f5)"
  edit_file="$(printf '%s' "$meta" | cut -d'|' -f6)"

  repo_dir="$WORK_DIR/repos/$id"
  dd_dir="$WORK_DIR/derived/$id"
  pkg_cache="$WORK_DIR/pkg-cache/$id"
  mkdir -p "$pkg_cache"

  echo ""
  echo "--- Project: ${id} (${license_id}, commit ${commit_sha:0:10}) ---"
  echo "    ${desc}"
  echo "    Cloning pinned commit and fetching dependencies before clock starts..."

  if ! clone_pinned "$id" "$repo_url" "$commit_sha" "$repo_dir" >"$OUT_DIR/logs/${id}-clone.log" 2>&1; then
    echo "    [FAIL] clone failed (see logs/${id}-clone.log)"
    PROJECTS_FAIL=$((PROJECTS_FAIL + 1))
    append_csv_row "$id" "$commit_sha" "clean_build" "0" "0.00" "clone_fail" "$(free_mem_mb)"
    continue
  fi

  if ! prepare_project "$id" "$repo_dir" "$pkg_cache" "$OUT_DIR/logs/${id}-prepare.log"; then
    echo "    [FAIL] dependency setup failed (see logs/${id}-prepare.log)"
    tail -n 20 "$OUT_DIR/logs/${id}-prepare.log" | sed 's/^/      /'
    PROJECTS_FAIL=$((PROJECTS_FAIL + 1))
    append_csv_row "$id" "$commit_sha" "clean_build" "0" "0.00" "prepare_fail" "$(free_mem_mb)"
    continue
  fi

  proj_had_fail=0
  run_i=1
  while [ "$run_i" -le "$RUNS" ]; do
    echo "    Run ${run_i}/${RUNS}:"

    # 1. Clean build for simulator (fresh DerivedData)
    rm -rf "$dd_dir"
    restore_edit "$repo_dir" "$edit_file"
    t0="$(now_sec)"
    if run_xcode_phase "$id" "clean_build" "$repo_dir" "$dd_dir" "$pkg_cache" "$OUT_DIR/logs/${id}-run${run_i}-clean.log"; then
      dt="$(elapsed_sec "$t0" "$(now_sec)")"
      fm="$(free_mem_mb)"
      echo "      clean_build:       ${dt}s (free mem: ${fm} MB)"
      append_csv_row "$id" "$commit_sha" "clean_build" "$run_i" "$dt" "ok" "$fm"
    else
      dt="$(elapsed_sec "$t0" "$(now_sec)")"
      fm="$(free_mem_mb)"
      echo "      clean_build:       FAIL after ${dt}s (see logs/${id}-run${run_i}-clean.log)"
      tail -n 15 "$OUT_DIR/logs/${id}-run${run_i}-clean.log" | sed 's/^/        /'
      append_csv_row "$id" "$commit_sha" "clean_build" "$run_i" "$dt" "fail" "$fm"
      proj_had_fail=1
      break
    fi

    # 2. Small source edit + incremental build (reusing DerivedData)
    apply_small_edit "$repo_dir" "$edit_file" "$run_i"
    t0="$(now_sec)"
    if run_xcode_phase "$id" "incremental_build" "$repo_dir" "$dd_dir" "$pkg_cache" "$OUT_DIR/logs/${id}-run${run_i}-incremental.log"; then
      dt="$(elapsed_sec "$t0" "$(now_sec)")"
      fm="$(free_mem_mb)"
      echo "      incremental_build: ${dt}s (free mem: ${fm} MB)"
      append_csv_row "$id" "$commit_sha" "incremental_build" "$run_i" "$dt" "ok" "$fm"
    else
      dt="$(elapsed_sec "$t0" "$(now_sec)")"
      fm="$(free_mem_mb)"
      echo "      incremental_build: FAIL after ${dt}s (see logs/${id}-run${run_i}-incremental.log)"
      tail -n 15 "$OUT_DIR/logs/${id}-run${run_i}-incremental.log" | sed 's/^/        /'
      append_csv_row "$id" "$commit_sha" "incremental_build" "$run_i" "$dt" "fail" "$fm"
      proj_had_fail=1
      break
    fi

    # 3. Unit tests on the iOS Simulator (test-without-building against the built products)
    t0="$(now_sec)"
    if run_xcode_phase "$id" "unit_tests" "$repo_dir" "$dd_dir" "$pkg_cache" "$OUT_DIR/logs/${id}-run${run_i}-tests.log"; then
      dt="$(elapsed_sec "$t0" "$(now_sec)")"
      fm="$(free_mem_mb)"
      echo "      unit_tests:        ${dt}s (free mem: ${fm} MB)"
      append_csv_row "$id" "$commit_sha" "unit_tests" "$run_i" "$dt" "ok" "$fm"
    else
      dt="$(elapsed_sec "$t0" "$(now_sec)")"
      fm="$(free_mem_mb)"
      echo "      unit_tests:        FAIL after ${dt}s (see logs/${id}-run${run_i}-tests.log)"
      tail -n 15 "$OUT_DIR/logs/${id}-run${run_i}-tests.log" | sed 's/^/        /'
      append_csv_row "$id" "$commit_sha" "unit_tests" "$run_i" "$dt" "fail" "$fm"
      proj_had_fail=1
      break
    fi

    run_i=$((run_i + 1))
  done

  restore_edit "$repo_dir" "$edit_file"
  rm -rf "$dd_dir"

  if [ "$proj_had_fail" -eq 0 ]; then
    PROJECTS_OK=$((PROJECTS_OK + 1))
  else
    PROJECTS_FAIL=$((PROJECTS_FAIL + 1))
  fi
done

TOTAL_DT="$(elapsed_sec "$TOTAL_T0" "$(now_sec)")"
echo "total_wall_seconds=${TOTAL_DT}" >> "$MACHINE_TXT"

write_summary

echo ""
cat "$SUMMARY_MD"
echo ""
echo "Total wall time: ${TOTAL_DT}s (projects ok=${PROJECTS_OK}, failed=${PROJECTS_FAIL})"
echo "Saved: ${RESULTS_CSV}, ${SUMMARY_CSV}, ${SUMMARY_MD}, ${MACHINE_TXT}"

if [ "$PROJECTS_OK" -eq 0 ]; then
  exit 1
fi
if [ "$STRICT" = "1" ] && [ "$PROJECTS_FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
