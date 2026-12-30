# How much faster is a Mac mini M6 than GitHub's macOS runner?

One script that times the same three real open-source iOS projects on both a Mac mini M6 and GitHub's hosted macOS runners (`xcode-27` and `macos-26`), with pinned commits, pre-fetched dependencies, three measured runs per step, and CSV output so anyone can verify or repeat the numbers.

Built and maintained by [Roomier](https://roomier.dev/mac/order?for=month) (Meridian 15 Ltd., Calgary). We rent dedicated Mac mini M6 machines in Calgary (12 cores, 16 GB RAM, Xcode 27.3 and the iOS Simulator preinstalled, US$139/month, US$59/week, US$15/day, leave any day and pay only for the days you had it; private repositories only as a GitHub runner).

## What it measures

For each project, dependencies are cloned and resolved before the clock starts. Each iteration uses a clean `DerivedData` folder of its own, runs three times, and reports the median (middle value):

1. **Clean build (`clean_build`)**: `xcodebuild build-for-testing` for the iOS Simulator from an empty `DerivedData` folder.
2. **Incremental build (`incremental_build`)**: edits one Swift source file (changing an internal string literal so the compiler actually recompiles and relinks) and runs `xcodebuild build-for-testing` against the warm `DerivedData`.
3. **Unit tests (`unit_tests`)**: `xcodebuild test-without-building` on a pre-booted iOS Simulator so build time is not double-counted.

### Pinned open-source projects

| Project | Commit | License | What it represents |
| --- | --- | --- | --- |
| [onevcat/Kingfisher](https://github.com/onevcat/Kingfisher) | `4f9de01bf1` | MIT | Pure Swift iOS image framework, zero external dependencies |
| [CocoaLumberjack/CocoaLumberjack](https://github.com/CocoaLumberjack/CocoaLumberjack) | `c2854577b6` | BSD-3-Clause | Mixed Objective-C and Swift iOS framework, zero external dependencies |
| [Ranchero-Software/NetNewsWire](https://github.com/Ranchero-Software/NetNewsWire) | `0c77501b18` | MIT | Full production iOS RSS app (18 local Swift packages + 4 remote Swift packages, zero CocoaPods) |

None of the three require CocoaPods, an Apple Developer account, or code signing.

## Run it yourself

On any Mac with Xcode and an iOS Simulator runtime installed (no `sudo` required):

```sh
git clone https://github.com/Meridian-15/ios-build-times.git && cd ios-build-times
./bench.sh
```

Results are written to `./bench-results/`:
- `results.csv`: every individual run with chip, cores, memory, macOS, Xcode, simulator, seconds, and free memory.
- `summary.csv`: median, min, and max per project and phase.
- `summary.md`: Markdown summary table.
- `machine.txt`: hardware and toolchain metadata.

Optional environment variables:
- `RUNS=3`: number of iterations per project (default `3`).
- `PROJECTS=kingfisher,cocoalumberjack,netnewswire`: subset of projects to run.
- `BENCH_XCODE=27.3`: preferred Xcode version (selected via `DEVELOPER_DIR` without `sudo`).
- `OUT_DIR=./bench-results`: where CSVs and logs go.

## GitHub Actions workflow

[`.github/workflows/benchmark.yml`](.github/workflows/benchmark.yml) runs `bench.sh` unchanged on both `xcode-27` (selecting Xcode 27.3 to match a Mac mini M6 running Xcode 27.3) and `macos-26` (Xcode 26.6, GitHub's `macos-latest` image). It runs on manual dispatch and once a week on Sundays at 06:00 UTC, prints the table to the job summary, and uploads CSVs and logs as build artifacts.

## What differs between the two sides

A fair comparison names every difference up front:
- **CPU and RAM**: GitHub's standard Apple Silicon runners (`macos-26`, `xcode-27`) are 3-core M1 virtual machines with 7 GB RAM and 14 GB SSD ([GitHub-hosted runners reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)). A Mac mini M6 has 12 cores and 16 GB RAM on bare metal with no other tenant on the machine.
- **Xcode version**: GitHub's `xcode-27` image ships Xcode 27.3 (alongside 27.1 default), which matches Xcode 27.3 on our M6. GitHub's `macos-26` image stops at Xcode 26.6, so `macos-26` numbers use a different compiler and SDK; every CSV row records the exact Xcode version and build number.
- **Caches and virtualization**: GitHub runners start from a fresh VM every job and share physical hosts with other tenants. Both sides here wipe `DerivedData` before every clean build so neither side gets a warm-cache advantage on `clean_build`.
- **When to stay on GitHub**: standard macOS runners are free on public repositories. On private repositories, compare your actual monthly billed minutes against a flat monthly Mac before switching.

## License

MIT. See [LICENSE](LICENSE).
