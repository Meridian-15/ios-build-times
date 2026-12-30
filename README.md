# iOS build times: a Mac mini M6 and GitHub's Mac runners, measured the same way

One script builds the same three open-source iOS projects on a Mac mini M6 and on GitHub's own Macs (`xcode-27` and `macos-26`). Every commit is pinned, packages are fetched before the clock starts, each step runs three times, and the middle time counts. Run it on your own Mac to see where yours stands.

Made by [Roomier](https://roomier.dev/mac/order?for=month&from=github) (Meridian 15 Ltd., Calgary). We rent out whole Mac mini M6 by the day, week or month, so we have a stake in the answer. That's why the script, the commits and every single run are here to check.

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

What is not the same on both sides:
- **Cores and memory**: GitHub's standard Apple silicon runners (`macos-26`, `xcode-27`) give a job 3 cores of an M1, 7 GB of memory and 14 GB of disk ([GitHub's reference](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)). The Mac mini M6 has 12 cores and 16 GB, and nobody else is on it.
- **Xcode**: GitHub's `xcode-27` image has Xcode 27.3, the same as our M6. Its `macos-26` image stops at Xcode 26.6, so those numbers come from another compiler and SDK. Every row of the CSV names the exact Xcode.
- **Caches**: GitHub's runners start clean for every job. Here both sides delete `DerivedData` before every clean build, so neither has a head start.
- **When GitHub is the better choice**: its standard Mac runners are free in public repositories, and with only a few builds a week they cost less in private ones too. Count your billed minutes first: [gh-mac-minutes](https://github.com/Meridian-15/gh-mac-minutes) does it for free.

## License

MIT. See [LICENSE](LICENSE).
