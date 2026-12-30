# Whole iOS workflows: GitHub's standard Mac and a Mac mini M6

Compiling is one part of a job. These are complete GitHub Actions workflows from eight public templates: get the code, install the packages, test or open the app in the iPhone simulator, take a picture of it, and build it for the iPhone. The same workflow ran on GitHub's standard Mac and on a rented Mac mini M6 connected as a runner. Then one line of each app was changed, and it ran on the M6 again.

Seconds from a job's start to its end, by GitHub's own clock, without the wait for a Mac. **One run each, December 29 and 30, 2026**, so read them as an example and not as an average. Two numbers in brackets are two jobs.

| Template | GitHub's standard Mac | It ran on | Mac mini M6, first time | Difference | Mac mini M6, one line changed |
| --- | --- | --- | --- | --- | --- |
| [Kotlin Multiplatform](https://github.com/Meridian-15/kotlin-multiplatform-ios-without-a-mac) | [1488](https://github.com/Meridian-15/kotlin-multiplatform-ios-without-a-mac/actions/runs/52646942115) | `xcode-27`, Xcode 27.0 | [304](m6/kotlin.json) | 4.9 times | [133](m6/kotlin-one-line-changed.json) |
| [React Native with Expo](https://github.com/Meridian-15/react-native-ios-without-a-mac) | [968](https://github.com/Meridian-15/react-native-ios-without-a-mac/actions/runs/52659285504) | `xcode-27`, Xcode 27.2 | [205](m6/react-native.json) | 4.7 times | [104](m6/react-native-one-line-changed.json) |
| [Tauri](https://github.com/Meridian-15/tauri-ios-without-a-mac) | [964](https://github.com/Meridian-15/tauri-ios-without-a-mac/actions/runs/52640609948) | `xcode-27`, Xcode 27.2 | [191](m6/tauri.json) | 5.0 times | [88](m6/tauri-one-line-changed.json) |
| [Flutter](https://github.com/Meridian-15/flutter-ios-without-a-mac) | [712](https://github.com/Meridian-15/flutter-ios-without-a-mac/actions/runs/52634703091) (588 + 124) | `macos-26`, Xcode 26.6 | [461](m6/flutter.json) (230 + 231) | 1.5 times | [70](m6/flutter-one-line-changed.json) (46 + 24) |
| [Capacitor](https://github.com/Meridian-15/capacitor-ios-without-a-mac) | [675](https://github.com/Meridian-15/capacitor-ios-without-a-mac/actions/runs/52648441373) | `xcode-27`, Xcode 27.2 | [59](m6/capacitor.json) | 11.4 times | [51](m6/capacitor-one-line-changed.json) |
| [SwiftUI](https://github.com/Meridian-15/swiftui-ios-without-a-mac) | [667](https://github.com/Meridian-15/swiftui-ios-without-a-mac/actions/runs/52649893563) | `xcode-27`, Xcode 27.2 | [78](m6/swiftui.json) | 8.6 times | [56](m6/swiftui-one-line-changed.json) |
| [.NET MAUI](https://github.com/Meridian-15/maui-ios-without-mac) | [570](https://github.com/Meridian-15/maui-ios-without-mac/actions/runs/52634762200) (394 + 176) | `xcode-27`, Xcode 27.2 | [158](m6/maui.json) (56 + 102) | 3.6 times | [89](m6/maui-one-line-changed.json) (45 + 44) |
| [Python with BeeWare](https://github.com/Meridian-15/python-ios-without-a-mac) | [544](https://github.com/Meridian-15/python-ios-without-a-mac/actions/runs/52646925828) | `xcode-27`, Xcode 27.2 | [281](m6/python-again-empty.json) | 1.9 times | [55](m6/python-one-line-changed.json) |

For the last column, the cache steps were taken out of the Kotlin, React Native, Tauri and Flutter workflows, because the M6 still has its files. GitHub's Macs start from nothing every time. With its cache filled, [Tauri took 624 seconds](https://github.com/Meridian-15/tauri-ios-without-a-mac/actions/runs/52652584903) there, and [Python 423](https://github.com/Meridian-15/python-ios-without-a-mac/actions/runs/52651544532).

Each number for GitHub leads to its public run. The M6 ran them in a private repository, so its steps and times are here as files.

## The first build, a second time

Before that last column, the M6 had been wiped, so each template was built from empty once more, this time without the cache steps in those four. Where the workflow was the same both times (Capacitor, SwiftUI, .NET MAUI), only chance is in the difference:

| Template | First time, morning | First time, afternoon |
| --- | --- | --- |
| Kotlin Multiplatform | 304 | [247](m6/kotlin-again-empty.json), without cache steps |
| React Native with Expo | 205 | [135](m6/react-native-again-empty.json), without cache steps |
| Tauri | 191 | [106](m6/tauri-again-empty.json), without cache steps |
| Flutter | 461 | [125](m6/flutter-again-empty.json) (73 + 52), without cache steps |
| Capacitor | 59 | [72](m6/capacitor-again-empty.json) |
| SwiftUI | 78 | [63](m6/swiftui-again-empty.json) |
| .NET MAUI | 158 | [136](m6/maui-again-empty.json) (86 + 50) |

About three minutes of Python's 281 seconds were waits: `pypi.anaconda.org`, where Briefcase looks for packages too, timed out again and again. Homebrew was also installing the tools below during its first 40 seconds.

## On GitHub's Mac, the simulator takes most of it

Taken from the logs of the public runs, one each. The middle column runs from starting the simulator to one picture of the open app, with up to half a minute in which our scripts wait until the app has drawn something.

| Workflow (its run) | Compile for the simulator | Start it, open the app, take a picture | Build for the iPhone, unsigned |
| --- | --- | --- | --- |
| [Capacitor](https://github.com/Meridian-15/capacitor-ios-without-a-mac/actions/runs/52648441373) | 51 s | **7 min 28 s** | 1 min 18 s |
| [React Native with Expo](https://github.com/Meridian-15/react-native-ios-without-a-mac/actions/runs/52659285504) | 3 min 16 s | **7 min 10 s** | 2 min 4 s |
| [Tauri](https://github.com/Meridian-15/tauri-ios-without-a-mac/actions/runs/52640609948) | 3 min 55 s | **6 min 1 s** | 4 min 2 s |
| [Kotlin Multiplatform](https://github.com/Meridian-15/kotlin-multiplatform-ios-without-a-mac/actions/runs/52646942115) | 1 min 24 s | **7 min 35 s** | 6 min 36 s |
| [Flutter](https://github.com/Meridian-15/flutter-ios-without-a-mac/actions/runs/52639945597) | 1 min 48 s | **8 min 19 s** | 1 min 8 s |
| [Python](https://github.com/Meridian-15/python-ios-without-a-mac/actions/runs/52646925828) | 48 s | **6 min 11 s** | 52 s |

On the M6, compiling and the simulator together took 27 seconds for Capacitor, 33 for Kotlin and for Flutter, and 52 for React Native and for Tauri. SwiftUI isn't in this table, because its workflow runs tests in the simulator, too: on GitHub's Mac, 3 min 30 s passed before the first test began.

If you stay with GitHub's Macs, let pull requests only compile (`xcodebuild build-for-testing`), and start the simulator on `main`.

## What wasn't the same

- **The simulator.** GitHub starts it on a fresh Mac for every job. On the M6 it had already run before. A Mac of your own keeps that head start, and it's a good part of the difference.
- **Xcode.** The M6 had 27.3. What GitHub's Macs had stands in the table.
- **Tools.** GitHub's Macs come with CocoaPods, Rust, Java and more. On the M6, Homebrew had installed CocoaPods, XcodeGen, Java and Rust beforehand, in 38 seconds.
- **Caches.** Both sides began with empty caches. In Flutter's 461 seconds on the M6, 353 went into getting Flutter and saving it to GitHub's cache. The tests and both builds took 65.

## What had to change besides `runs-on`

- **An exact Xcode version.** Kotlin asked for 27.0 and .NET MAUI for 27.2, and the M6 has 27.3. For .NET that also means the workload set `11.0.101.2`.
- **Rust.** Homebrew keeps `rustup` out of the PATH: `echo /opt/homebrew/opt/rustup/bin >> "$GITHUB_PATH"`.
- **Python, on most Macs of your own.** The installer of `actions/setup-python` for 3.13 calls `sudo`. That stopped the workflow in the morning, because the account on the M6 has no administrator rights. Since the afternoon, our Macs let this installer through, and the 281 and 55 seconds are the workflow as it is. On another Mac without `sudo`, take Python from Homebrew: `brew install python@3.13`, then `python3.13 -m venv`.

## When GitHub is the better choice

Its standard Macs are free in public repositories, and for a few builds a week they cost less in private ones, too. [gh-mac-minutes](https://github.com/Meridian-15/gh-mac-minutes) counts what yours cost, for free. A Mac of your own as a runner is for private repositories only: in a public one, a stranger's pull request could run code on it.

The M6 is one of ours: we're [Roomier](https://roomier.dev/mac/order?for=month&from=github), and we rent out whole Macs by the day, week or month. `npx -y roomier runner` connected it to the repository.
