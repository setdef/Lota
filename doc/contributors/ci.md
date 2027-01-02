<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Continuous Integration

Lota ships for five desktop platforms and builds for two phone systems, and nobody's computer runs all of them. So trunk runs every platform GitHub's free runners can run, and a red job there stops all other work until it is fixed or reverted. This page says what each workflow checks, and how Cutter's build cop keeps trunk green.

## What runs on a push

Two workflows judge trunk. The quick gate runs on every push, on Linux and Windows, and answers first: in about 15 minutes with a warm compiler cache, and longer after a change to a header every binding includes. The full run takes an hour or more, much of it waiting for macOS runners, so it runs on the newest push that has arrived when the run before it ends.

`.github/workflows/quick-gate.yml` runs `bundle exec rake quick_gate` ([development.md](development.md)) on Ubuntu 22.04 for x86_64, set up as the gate job below is, and the Windows build and tests on x64 (`windows.yml`, below), which take about as long. Beside them, a job runs `rake cpp:tidy` over all of Lota's C++ on Linux when the push changes what clang-tidy reads (`CppGates::TIDY_READS`), since the quick gate's own clang-tidy reads only the sources Linux alone compiles. It doesn't use a macOS runner, so clang-tidy's verdict on the code only macOS compiles, Objective-C++ and `__APPLE__` branches, comes from the full run. GitHub's free plan runs five macOS jobs at once, and a macOS job for every push would hold up the full run's, which check all that it would. It is a workflow of its own because GitHub finishes a run, and the build cop judges it, only when its last job ends, and the full run's phone and iOS kit jobs end an hour or more after its desktop jobs. Each push to trunk gets a run of its own, never canceled, so the build cop can judge each commit alone and name the one that broke the quick gate. A commit that breaks something only on macOS shows in the full run.

A job of the quick gate's also runs [Alibi](https://github.com/setdef/Alibi) on Ubuntu 24.04, which fails a check switched off with no alibi ([development.md](development.md#switching-a-check-off)), and [CrossLint](https://github.com/setdef/CrossLint), which fails files that no longer relate as `.config/crosslint/` says ([development.md](development.md#how-files-relate)). The other Linux jobs run on Ubuntu 22.04, whose glibc 2.35 is older than either's Linux build needs, so there `rake lint:alibi` and `rake lint:crosslint` skip. The macOS gate runs both too.

`.github/workflows/new-tests.yml` runs `rake red_before_green` over the commits each push to trunk brings ([development.md](development.md)). When it's red, a new test was never seen failing. That says how a commit was tested, not that it broke anything, so nothing reverts the commit, and the red check on it is the only notice. Whoever pushed it shows that the test can fail, or fixes it in another commit.

`.github/workflows/mutation.yml` runs `rake mutation` over all of `lib/` ([development.md](development.md#what-the-tests-miss-rake-mutation)), once a day and when someone starts it. It takes hours, so no push and no release waits for it, and nothing reverts a commit for it.

`.github/workflows/ci.yml` runs on every push to a branch but the ones that Cutter makes (`bisect/` branches and `stable`), on the tag `v1.0.0` and no other ([releasing.md](releasing.md)), and by hand. A push to a branch cancels the run before it on that branch. A run on trunk or a `release/` branch is never canceled once it starts, but only the newest push waits for it: GitHub cancels a waiting run when a newer push joins the queue. A rerun of a run's failed jobs, and a run that Cutter or a person starts, wait in no such queue, so no push replaces them. This is how Cutter has [one run test several pushes](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/build-cop.md#testing-several-pushes-in-one-run). A run asks for 16 macOS jobs, some 390 runner-minutes, so a run for every commit would queue hours deep. One run proves every commit up to its own.

Every run does all of its work, whatever changed, and builds every file of a release, so the build cop can tell which commit broke one. Its jobs:

- **Prepare**, Cutter's workflow, which gives every other job the commit to check out. When CHANGELOG.md lists something new, that is a commit it makes on trunk, with the next version's number and dated heading ([releasing.md](releasing.md)). A job that calls a workflow of Lota's passes the commit on as the input `commit`.
- **Public API**, which calls `api.yml` to run `rake api:check`, and fails when something of Lota's API broke since the last release and nobody marked it in `CHANGELOG.md`. It also runs `rake release:ruby`, which keeps 1.0.0 off a preview of Ruby ([releasing.md](releasing.md)). The quick gate calls it too, so the run of the push that brought either fails.
- **Gate**, on macOS 26 on Apple Silicon (`macos-26`), and **Gate (x86_64-linux-gnu)** and **Gate (aarch64-linux-gnu)** on Ubuntu 22.04. Each runs `bundle exec rake`, fails if the gate changed a file (its autocorrect would otherwise pass unnoticed), and builds the precompiled gem with `rake package:native` as an artifact.
- **Delivery**, one for each of those three, which installs that gem on a fresh runner and runs Lövetest from it.
- **Every game compared with LÖVE**, which the run skips when the macOS gate skipped a comparison, so that it releases nothing ([releasing.md](releasing.md)).
- **Windows build** and **Delivery** for x64 and ARM64, which build and test the Windows gems without the gate ([windows.md](windows.md)). The build and its tests are `windows.yml`, which the quick gate calls too.
- **Phones**, which calls `phones.yml`.
- **iOS kit**, which calls `ios-kit.yml` for `test/games/winkit`, and **iOS kit, called as a game's CI calls it**, which calls `ios-kit-caller.yml`.
- **Phone engines**, which calls `phone-engine.yml` to build LÖVE's engine for each iOS slice and Android ABI from the run's commit, as the four bundles a release publishes and their SHA256SUMS, then Lota's extension for each against them, inside a Fledge project of the phone sample game, as four bundles more with their own SHA256SUMS.
- **Fuse**, which calls `fuse.yml` with the library gems this run built, once they are built, and builds and checks the gem of Lota's app.
- **Release files**, which gathers what a release publishes in the artifact `release`, once every job above passed: the gems of Lota's app that the run verified, its phone engines and extensions, the source gem, which it builds with them pinned in it, and the Lota app and fuser the Fuse jobs built and ran ([releasing.md](releasing.md)).
- **Release**, Cutter's workflow, which tags the commit that **Prepare** made, and publishes the release's files, when every other job passed.
- **RubyGems.org**, Cutter's workflow, which pushes the release's gems to RubyGems.org ([releasing.md](releasing.md#rubygemsorg)). It stays green when a push fails.
- **Pin the phone engines**, which pins what the release published in `ext/lota/phone/engines.txt` on trunk, and starts the quick gate there. The run stays green when it fails ([releasing.md](releasing.md)).

## Time limits

GitHub fails a step that runs past its `timeout-minutes`, and cancels a job that runs past the job's. Cutter's build cop blames a commit for a job that failed, never for one that was canceled. So in CI and the quick gate, and in the workflows they call, every step that runs a script or an action of the repository's has a limit, and so does the step that runs the tests in the Android emulator. A job's limit is at least 30 minutes more than its longest step's, so that a hung step reaches its own limit first, after the steps before it have had their time. A job that may fail without failing its run, as **Pin the phone engines** may, needs no limit on its steps.

A step's limit is well above the longest its step has taken, since a passing step that reaches it fails like a hung one. A step that downloads has at least 20 minutes, which covers the waits of `bin/retry` (below).

## Downloads

A download server that fails for a few minutes should fail no job, so a step that only fetches or installs something is tried again for about four minutes. A workflow's script runs it through `bin/retry`, and `test/tasks/workflow_downloads_test.rb` fails on one that doesn't, or on a build that does. The rake tasks that fetch sources wait as long themselves, as does a phone build that fetches Lota's engine. An action can't go through a script, so `.github/actions/mise` and each use of `msys2/setup-msys2` are steps written out again after a pause.

What builds or runs the thing a job tests is never tried again, since a second try would hide a fault that shows only now and then. So an outage of a few minutes can still fail a job during a download that such a command makes itself, with no command of its tool that fetches it first:

- The builds of the fuser, Lota's app, and the gem of its app lock Lota's gem and install Fledge with Bundler, without the waits above. The fuser and `.github/app_gem.sh` lock and download a game's gems the same way.
- `rake android:player` locks and installs its project's gems and Fledge the same way, and runs `fledge android project` and Gradle.
- `fledge build`, `fledge ios project`, and `fledge android project` download Ruby's runtimes and the app's gems with Fledge's waits, which are seconds.
- Gradle builds offline from a cache of an earlier run's downloads. A run with none, such as the first with a new version of Fledge, downloads as it builds.

`android-emulator-runner` both downloads the emulator and runs the tests in it, and running tests again until they pass would hide a flaky one. So a step before it downloads the emulator and its system image, with retries. The action still asks Google for what it installs, once.

These retry only as GitHub and Cutter wrote them: `actions/checkout` of Lota and of a game, the caches and artifacts, and the jobs of Cutter's workflows. An outage longer than four minutes fails the job, and the build cop runs it again (below).

## The gate jobs

The macOS runner's session is logged in, so the tests open real windows there as on your Mac. The Linux runners draw on Xvfb displays with Openbox, as LÖVE's own Linux CI runs Lövetest, and cache the libraries `rake dependencies` builds. The jobs start the displays themselves and name them in `LOTA_GATE_DISPLAYS`; without that, `rake` starts its own ([development.md](development.md)). Compiled objects come from ccache, which reuses one only when the compiler, its arguments, and every file it reads are the same.

`LOTA_GATE_DISPLAYS` gives each of the gate's lanes its own X display on Linux, in `tasks/gate.rake`'s order. The Linux gate starts one for each lane that opens windows ([parity.md](parity.md) says why a lane needs its own).

### When a lane hangs

GitHub ends a step that runs past its time and prints nothing about why. So the gate ends a hung lane itself, first, and each step that runs it has room for that. Each lane may run 47 minutes (`LOTA_GATE_LANE_TIMEOUT`, in seconds), and the macOS Gate step 70: before its lanes start, the gate builds for about three minutes, but for ten when a header every binding includes has changed and ccache misses each file that includes it, and its diagnosis takes up to about two. `Gate::LANE_TIMEOUT` in `tasks/gate.rb` keeps the arithmetic. The quick gate's lanes may run 20 minutes, and its step 50: before its lanes start, the quick gate builds the sanitized tree as well as the engine, which together have taken up to 22 minutes when that header changed. `quick-gate.yml` keeps that arithmetic.

While lanes run, the gate prints a line, stamped in UTC, as each check starts and ends, and every minute (`LOTA_GATE_HEARTBEAT`) names each check still running and how long it has run. A lane past its budget is diagnosed: the gate prints the check's output so far, every process under it as `ps` lists them, and a one-second stack sample of each, taken with `/usr/bin/sample` on macOS and with `eu-stack` or `gdb` on Linux where either is installed. Then it ends the check's process group and fails the check as TIMED OUT.

### Tools

CI installs every tool, Ruby among them, as a contributor does: mise installs what `mise.toml` pins (`.github/actions/mise`), and the action puts Ruby's folder first on the `PATH`. Ruby has both JITs on macOS and Linux, and each gate job's `test/parity/bench_games_test.rb` runs Lota under ZJIT and fails if it gets the interpreter. mise's installs are cached under a key of `mise.toml`'s hash, but mise itself, and MSYS2's base on Windows, download from GitHub's releases on every run.

## The gem's checks

The gate and the delivery jobs check the library gem that each app ships, not only the code that builds it ([packaging.md](design/packaging.md)).

`rake package:native` builds the precompiled gem for the platform it runs on (`tasks/native_gem.rb`). It carries the extension, the libraries it loads (frameworks on macOS, shared libraries on Linux, with their rpaths pointed into the gem), and a record of who wrote them under which licenses, by the REUSE Specification, written from `ext/lota/licenses.rb`. A library or source file that record does not name stops the build, and so does a gem `reuse lint` does not call compliant. OpenAL Soft's source archive goes into the gem, as its license asks.

`rake package:check` checks that the source gem's install stops with a message listing Lota's platforms, runs `reuse lint` on the precompiled gem's unpacked package, checks each source archive the record names, and loads the gem.

`rake package:install` builds the gem and delivers it, as `rake "package:deliver[path/to/gem]"` delivers a gem built elsewhere. It installs the gem into an empty `GEM_HOME`, runs `lota --version`, and runs `lota` on two games: one that opens a window and quits with a status of its own, and `test/lovetest/game`, which runs the translated Lövetest against LÖVE's expected images. Lövetest's run must run every test Lota translates, fail none, and skip exactly the tests the gate's own Lövetest test expects to skip on that system, where the window game first prints what only the machine knows, whether its renderer has GLSL 4 and whether it has an accelerometer or a gyroscope (`tasks/lovetest_delivery.rb`); the log gives Minitest's counts. Each run plays sound to OpenAL Soft's null backend, must end with its expected status and output, and must load Lota and its libraries only from the installed gem, never from the repository's `lib/`. Both tasks fail on any warning `gem build` prints. The Delivery jobs run `package:deliver` on a runner that builds nothing; on Windows they run it through `.github/windows_checks.rb`, without Bundler ([windows.md](windows.md)).

The gem that developers install holds Lota's app. `fuse.yml` builds it on each platform with `rake package:app`'s code, in its job **Build the app's gem**. The job **Install the app's gem with Ruby 3.4** then installs it on a runner whose `PATH` has no Ruby 4.1, and runs `.github/app_gem.sh`, which does what a developer does: a game with a window, started from another folder with arguments, and with variables of the developer's Ruby that mustn't reach it; a game with a `Gemfile`, whose gems Ruby 3.4 installs first, which Lota must refuse, and then a ruby of the release of outfit-rb/builds that `mise.toml` pins, which the job unpacks off the `PATH`; the game's test on that ruby; the same game with Lota in its `Gemfile`; and an app of that game, made with the fuser that the run built, which must have Lota once. One of the gems compiles, except on Windows, where the job has no compiler. What passes is what a release publishes.

## Phones

`phones.yml` takes the steps of [the phone guide](../guide/phones.md) on Lota's sample game, `test/games/phone`. On macOS it builds the Xcode project with Fledge, builds it for the Simulator and for devices, Debug and Release, with signing off, archives it, and runs the game in an iPhone 17 Pro and an iPad Pro 13-inch (M5) Simulator, as built and as a copy whose `Info.plist` has an audio category, reading from outside each app, with a library loaded into it (`.github/phones/app_probe.m`), its audio session's category, its status bar, and iOS's controllers. The game must have as many joysticks as iOS has controllers, and the status bar must show until the game goes fullscreen, and then go. On Ubuntu 24.04 it builds the Gradle project with the NDK, builds a debug APK, a release APK, and an App Bundle, signs the release builds with a key made for the run, and runs the debug APK on `x86_64` emulators of Android 16 (API 36) and Android 14 (API 34), sending the game home and back. A game that prints, draws, plays its tone, saves a file, and quits with status 0 passes. In the Simulator it must then start again. Each emulator also runs Lota's app (`rake android:player`), which must be offered for the sample game zipped as a `.lota` in the Download folder, and play it from its `content://` URI, whether the app is showing its "no game" screen, not running, or left by an earlier game (`.github/phones/android_player.sh`). The Gradle build takes Gradle, the Android Gradle plugin, and what they depend on from a cache that trunk's last run with the same Gradle files saved, and runs offline, so Maven Central can be down. A new version of Fledge changes those files, and the first run with it downloads them. `test/tasks/phone_host_test.rb` checks the hosts against the engine: that the Activity loads every shared library the Android engine links, and has every method LÖVE's `src/common/android.cpp` calls on it.

CI boots only `x86_64` emulators and has no device, so nothing in CI runs the `arm64-v8a` build or a device build. Whether one of GitHub's arm64 runners can boot an arm64 emulator is not recorded here.

## The iOS kit

`ios-kit.yml` builds any Lota game's Xcode project from Lota's iOS host, for a game's own CI to call ([the phone guide](../guide/phones.md) shows the call). Its scripts are in `ipad/`. Lota's CI calls it on every full run for `test/games/winkit`, and through `ios-kit-caller.yml` for `test/games/sample_game` as a game's CI would, with the run's own commit as `lota_ref`. The two copies together take about three quarters of a full run's macOS minutes. Neither has a schedule of its own, and nothing is released unless both kits pass.

### What it checks

Three jobs run on `macos-26` with the newest Xcode there:

1. **The project.** It builds SDL3 for iOS, lays the game out (`ipad/prepare.rb`), runs `fledge ios project`, fails if anything Xcode reads names a path on the runner, and uploads the kit.
2. **A fresh Mac, in portrait.** A second runner, with no Lota, Fledge, XcodeGen, or bundle, unpacks the zip and builds it for the Simulator and, with signing off, for devices, Debug and Release. `ipad/check_app.rb` reads each built `Info.plist`: the display name character for character, the identifier, the device families, the orientations, the status bar, the launch screen, the input and audio keys, and the icon. `ipad/simulator.rb` then runs the app in an iPad Pro 13-inch, an iPad (A16), an iPad mini, an iPhone 17 Pro, and an iPhone 16e when the runtime has one: on each, two normal launches and one idle launch, keeping screenshots, the app's log, its data container, and any crash report.
3. **Landscape, touch, and rotation.** A third runner adds a UI test target to a copy of the project, which the kit never holds. A UI test turns each Simulator to landscape and holds it there while `simctl` runs the same launches. The first UI test on a fresh runner has spent seven minutes starting and then never connected, so one that has not turned its device in seven minutes is started once more before the device fails. On the iPad Pro and the iPhone 17 Pro a second UI test taps known points in portrait, turns the device, taps again, and turns it back, with a screenshot at each stage. XCTest never launches the app itself, since its launch sets `OS_ACTIVITY_DT_MODE` and the game's output would miss the log.

A launch passes when no crash report appears, no line holds `[BUG]`, and every quit or exit its log shows has status 0, or, with none, the app is still running when its time is up. A normal launch's output must also match `smoke_expect` when a caller gives one. Each job writes its verdicts to `results-portrait.json` or `results-landscape.json`.

`test/games/winkit`'s probe (`WINKIT_DPI_PROBE=1`) prints the window's scale, its sizes in units and pixels, its safe area, and where each tap landed, and the push run taps with it on, so a change to how touches map to pixels shows up there.

### Why the host sets what it sets

`ext/lota/phone/host/ios` is the host the kit and the phone guide both use. Each choice keeps a lesson the first kits taught:

- **`OS_ACTIVITY_DT_MODE` stays unset.** With it in the environment, whatever its value, the unified log copies every entry to standard error, and forwarding standard error to the log would feed the app its own output until it froze. The host and Fledge's runtime both leave the streams alone when it is set, and the kit's scheme never sets it. Xcode's console and XCTest's launches do set it, so their output stays on the app's own streams.
- **Standard output is written line by line.** On a phone `$stdout` is never a terminal, and Fledge's runtime still writes each line as the game prints it, as Ruby writes to a terminal, with `$stdout.sync` false as under `ruby main.rb`, so a game's lines reach the log as it prints them.
- **The audio session's category is the game's to choose, as in LÖVE.** LÖVE's boot sets `playback` for either value of `t.audio.mixwithsystem`, so the host leaves the category alone, and a developer's `LotaAudioSessionCategory` is applied by Lota's boot after that setting, where the host, which runs before it, would be overridden.

### What no run proves

No Simulator signs, installs over a cable, reads a real accelerometer, or plays through a speaker. Whether the device build signs, installs, runs at the device's frame rate, sounds right, and honours the silent switch is found out on a device, and the playtest questions the kit carries ask about it.

## Fuse

`fuse.yml` checks the apps that the fuser makes of games, and Lota's own apps ([packaging.md](design/packaging.md)), on a runner of each of the five platforms, from the library gem that this run built. Linux runs on Ubuntu 24.04, since Fledge's runtime for Linux on ARM64 needs glibc 2.39.

**Make apps with the fuser** builds the fuser, as `rake fuser` builds it, and runs it from the archive that a person downloads. `.github/fuser_apps.sh` makes an app of each of these games in `test/games`, with the system's own `PATH` and variables alone:

- `fuser`, with no `Gemfile`, while every request to the network fails.
- `fuse`, with none either, which restarts once, opens a window, draws the screen Lövetest's captureScreenshot test captures, with Lövetest's logo and font, and saves a screenshot of it. The check compares that with Lövetest's expected image by Lövetest's rule (`tasks/lovetest_image.rb`). It draws with Metal on macOS, and on Mesa's llvmpipe elsewhere: on Linux under Xvfb with Openbox, and on Windows with MSYS2's `opengl32.dll` beside the app's program.
- `fuse_gems`, whose lockfile locks an older gem than its `Gemfile` allows.
- `fuse_path_gems`, whose `Gemfile` names a gem in a folder of the game by path, and another in its `development` group, which the app must leave out.
- `fuse_native`, which asks for a C extension and for Lota itself. On Windows, Fledge finds the compiler in the MSYS2 that `MSYS2_PATH` names.
- `fuse_sandbox`, on macOS alone, which restarts under the App Sandbox (`.github/sandbox_run.sh`).

Each app must come with the system's installer. The script unpacks the app's archive under a folder whose name has a space, checks its notices, and its seal on macOS, has it check itself with `--lota-check`, and runs it with no Ruby on its `PATH`. `.github/fuse_check.rb` then checks that it quit with 3, ran fused, saved under its identity alone, played a sound, and printed what only its gems print. A game with gems must also make no app, and say that Bundler couldn't reach a server, while the network fails. The apps are kept as the artifact `fused-PLATFORM`, and the fuser's own archives as `fuser-PLATFORM`, which a release publishes.

On x86_64 Linux, the job also runs the fuser in a Debian image with neither Git nor a compiler (`.github/bare_fuser.sh`). There it must make a working app of a game with no gem, though the game has a `.gitignore`, and make nothing of `fuse_native`, but say which gem it was and what to install.

**Build Lota's app** builds that app, as `rake player` builds it. Given a `.lota` of `test/games/fuser` and no Ruby on its `PATH`, the app must play it unfused and save under Lota's folder, as `lota` saves; given nothing, it must still show its no-game screen ten seconds on, on macOS and Linux. Its archives are kept as the artifact `player-PLATFORM`, which a release publishes too.

Run by hand, with the library gems of a CI run (`gems_run`), the fuser makes an app of another public game instead (`game_repository`, `game_ref`, `game_path`), and on x64 Windows the job runs the app for up to 50 seconds on llvmpipe, keeping what it printed and screenshots of the desktop.

## Keeping trunk green

A commit the pre-push checks let through can still break a full run, and a full run takes an hour or more and holds every commit pushed while the run before it went on. Waiting for someone to bisect leaves trunk red for everyone meanwhile, so Cutter's build cop finds the commit and reverts it (`.github/workflows/build-cop.yml`). It runs when a full run or a quick gate run ends, and judges each push by its quick gate first, so a commit that the quick gate finds broken is reverted alone, long before the full run's verdict on its batch. Nothing else reverts.

Cutter's documentation describes it: [The build cop](https://github.com/setdef/Cutter/blob/v3.6.1/docs/reference/build-cop.md) has each step it takes and what it never reverts, and [Why the build cop reverts](https://github.com/setdef/Cutter/blob/v3.6.1/docs/explanation/build-cop.md) how it avoids blaming a good commit.

### If your commit was reverted

The revert's message has a link to the run that failed and the jobs that failed in it. Read what failed there, then bring your change back, fix it, and push it: [If the build cop reverted your commit](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/build-cop.md#if-the-build-cop-reverted-your-commit) has the commands. If you did nothing wrong, because a server was down for hours, land the commit again as it was.

### If the build cop files an issue

It files an issue, labeled `cutter`, for what it can't put right: [If a build cop's issue asks for you](https://github.com/setdef/Cutter/blob/v3.6.1/docs/how-to/build-cop.md#if-a-build-cops-issue-asks-for-you).

### What costs nobody a commit

- **A new test that never failed.** `new-tests.yml` is a workflow that the build cop doesn't follow.
- **A runner whose GPU hung.** The parity harness skips a test whose reference love's GPU hung ([parity.md](parity.md), "The Metal watch"), so the run stays green, and releases nothing ([releasing.md](releasing.md), "A run that didn't compare every game"). A hang that repeats under Lota alone fails its test, and is the code's.
- **A failed pin of the phone engines,** which leaves the run green.
