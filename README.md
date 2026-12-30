# iOS build times: a Mac mini M6 and GitHub's Mac runners, measured the same way

One script builds the same three open-source iOS projects on a Mac mini M6 and on GitHub's own Macs (`xcode-27` and `macos-26`). Every commit is pinned, packages are fetched before the clock starts, each step runs three times, and the middle time counts. Run it on your own Mac to see where yours stands.

Made by [Roomier](https://roomier.dev/mac/order?for=month&from=github) (Meridian 15 Ltd., Calgary). We rent out whole Mac mini M6 by the day, week or month, so we have a stake in the answer. That's why the script, the commits and every single run are here to check.

## Results, December 30, 2026

The middle one of three runs, in seconds. The M6 and `xcode-27` had Xcode 27.3. `macos-26` had its newest finished one, 26.6, so that column has another compiler, too. Every single run is in [`results/2026-12-30`](results/2026-12-30). GitHub's Macs vary from run to run: its three clean builds of NetNewsWire on `xcode-27` took 139, 189 and 210 seconds, and one more that night, [with a log of every second](results/2026-12-30/github-xcode-27-trace), took 129. The same traced build on the M6 [took 20](results/2026-12-30/mac-mini-m6-trace).

**The whole script, downloads included:** 3 min 9 s on the M6, 35 min 9 s on `xcode-27`, 34 min 32 s on `macos-26`.

| Project | Step | Mac mini M6 | GitHub `xcode-27` | GitHub `macos-26` | M6 against `xcode-27` |
| --- | --- | ---: | ---: | ---: | ---: |
| NetNewsWire | Clean build | 18.20 | 189.39 | 236.50 | 10.4 times |
| NetNewsWire | Incremental build | 6.22 | 57.62 | 63.49 | 9.3 times |
| NetNewsWire | Unit tests | 3.43 | 41.24 | 37.86 | 12.0 times |
| Kingfisher | Clean build | 7.26 | 68.65 | 66.68 | 9.5 times |
| Kingfisher | Incremental build | 3.83 | 48.76 | 36.73 | 12.7 times |
| Kingfisher | Unit tests | 7.95 | 33.57 | 95.10 ¹ | 4.2 times |
| CocoaLumberjack | Clean build | 5.13 | 43.40 | 49.08 | 8.5 times |
| CocoaLumberjack | Incremental build | 1.57 | 16.03 | 16.65 | 10.2 times |
| CocoaLumberjack | Unit tests | 1.21 | 7.68 | 13.51 | 6.3 times |

¹ One of three runs failed, with 2 of 705 tests, so this is the middle of the other two.

GitHub's numbers are from [this run](https://github.com/Meridian-15/ios-build-times/actions/runs/52643729975). There, one run can take much longer than the next: the first incremental build of Kingfisher took 336 seconds, the other two 49 and 39. [What the difference means in money, and when GitHub is still the better choice](https://roomier.dev/mac/mac-mini-m6-vs-github-macos-runner?from=github).

**Whole workflows, too:** the complete GitHub Actions jobs of eight app templates, from Flutter to SwiftUI, [on GitHub's Mac and on the M6](whole-workflows/README.md). SwiftUI took 667 seconds there and 78 here, and 56 after one changed line.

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
- `BENCH_TRACE=1`: every line of a build log starts with the second it came, so you see where the time goes.

## GitHub Actions workflow

[`.github/workflows/benchmark.yml`](.github/workflows/benchmark.yml) runs `bench.sh` unchanged on both `xcode-27` (selecting Xcode 27.3 to match a Mac mini M6 running Xcode 27.3) and `macos-26` (Xcode 26.6, GitHub's `macos-latest` image). It runs on manual dispatch and once a week on Sundays at 06:00 UTC, prints the table to the job summary, and uploads CSVs and logs as build artifacts.

## What differs between the two sides

What is not the same on both sides:
- **Cores and memory**: GitHub's standard Apple silicon runners (`macos-26`, `xcode-27`) give a job 3 cores of an M1, 7 GB of memory and 14 GB of disk ([GitHub's reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)). The Mac mini M6 has 12 cores and 16 GB, and nobody else is on it.
- **Xcode**: GitHub's `xcode-27` image has Xcode 27.3, the same as our M6. Its `macos-26` image stops at Xcode 26.6, so those numbers come from another compiler and SDK. Every row of the CSV names the exact Xcode.
- **Caches**: GitHub's runners start clean for every job. Here both sides delete `DerivedData` before every clean build, so neither has a head start.
- **When GitHub is the better choice**: its standard Mac runners are free in public repositories, and with only a few builds a week they cost less in private ones too. Count your billed minutes first: [gh-mac-minutes](https://github.com/Meridian-15/gh-mac-minutes) does it for free.

## License

MIT. See [LICENSE](LICENSE).
