<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Continuous Integration

Lota ships for five desktop platforms and builds for two phone systems, and nobody's computer runs all of them. So trunk runs every platform GitHub's free runners can run, and a red job there stops all other work until it is fixed or reverted. This page says what each workflow checks, and how the automatic revert keeps trunk green.

## What runs on a push

Two workflows judge trunk. The quick gate runs on every push, on Linux and Windows, and answers first: in about 15 minutes with a warm compiler cache, and longer after a change to a header every binding includes. The full run takes an hour or more, much of it waiting for macOS runners, so it runs on the newest push that has arrived when the run before it ends.

`.github/workflows/quick-gate.yml` runs `bundle exec rake quick_gate` ([development.md](development.md)) on Ubuntu 22.04 for x86_64, set up as the gate job below is, and the Windows build and tests on x64 (`windows.yml`, below), which take about as long. Beside them, a job runs `rake cpp:tidy` over all of Lota's C++ on Linux when the push changes what clang-tidy reads (`CppGates::TIDY_READS`), since the quick gate's own clang-tidy reads only the sources Linux alone compiles. It doesn't use a macOS runner, so clang-tidy's verdict on the code only macOS compiles, Objective-C++ and `__APPLE__` branches, comes from the full run. GitHub's free plan runs five macOS jobs at once, and a macOS job for every push would hold up the full run's, which check all that it would. It is a workflow of its own because GitHub finishes a run, and the automatic revert judges it, only when its last job ends, and the full run's phone and iOS kit jobs end an hour or more after its desktop jobs. Each push to trunk gets a run of its own, never canceled, so the automatic revert can judge each commit alone and name the one that broke the quick gate. A commit that breaks something only on macOS shows in the full run.

`.github/workflows/new-tests.yml` runs `rake red_before_green` over the commits each push to trunk brings ([development.md](development.md)). When it's red, a new test was never seen failing. That says how a commit was tested, not that it broke anything, so nothing reverts the commit, and the red check on it is the only notice. Whoever pushed it shows that the test can fail, or fixes it in another commit.

`.github/workflows/ci.yml` runs on every push to a branch, on the tag `v1.0.0` and no other ([releasing.md](releasing.md)), and by hand. A push to a branch cancels the run before it on that branch. A run on trunk is never cancelled once it starts, but only the newest push waits for it: GitHub cancels a waiting run when a newer push joins the queue. A rerun of a trunk run's failed jobs, and a run someone starts, wait in no such queue, so no push replaces them. A run a workflow starts on trunk does wait there, since it stands for a push made with a run's token, which starts nothing: the commit that records a release, or a revert. A run asks for about eight macOS jobs, some 175 runner-minutes, so a run for every commit would queue hours deep. One run proves every commit up to its own, and a release takes whichever commit the finished run proved, so coalescing delays no release ([releasing.md](releasing.md)). Its jobs:

- **Proven already**, which asks Cutter whether the commit only records a release on top of a commit whose run passed. When it does, the run skips every job that builds or tests ([Cutter's reference](https://github.com/setdef/Cutter/blob/v0.10.21/docs/reference/proven.md)).
- **Next version**, which asks Cutter what the run's commit would release as, and **Decide the version**, which passes that on to every job that builds, so that everything the run builds carries it ([releasing.md](releasing.md)).
- **Public API**, which calls `api.yml` to run `rake api:check`, and fails when the commit breaks Lota's API since the last release and `CHANGELOG.md` has no **Breaking:** entry ([releasing.md](releasing.md)). The quick gate calls it too, so the run of the push that brought the break fails.
- **Gate**, on macOS 26 on Apple Silicon (`macos-26`), and **Gate (x86_64-linux-gnu)** and **Gate (aarch64-linux-gnu)** on Ubuntu 22.04. Each runs `bundle exec rake`, fails if the gate changed a file (its autocorrect would otherwise pass unnoticed), and builds the precompiled gem with `rake package:native` as an artifact.
- **Delivery**, one for each of those three, which installs that gem on a fresh runner and runs Lövetest from it.
- **Windows build** and **Delivery** for x64 and ARM64, which build and test the Windows gems without the gate ([windows.md](windows.md)). The build and its tests are `windows.yml`, which the quick gate calls too.
- **Phones**, which calls `phones.yml`.
- **iOS kit**, which calls `ios-kit.yml` for `test/games/winkit`, and **iOS kit, called as a game's CI calls it**, which calls `ios-kit-caller.yml`. The second runs only in a run that builds a release's files (see the iOS kit, below): one whose commit would release as a version, or one started by hand on a branch.
- **Phone engines**, which calls `phone-engine.yml` to build LÖVE's engine for each iOS slice and Android ABI from the run's commit, stamped with its version, as the four bundles a release publishes and their SHA256SUMS, then Lota's extension for each against them, inside a Fledge project of the phone sample game, as four bundles more with their own SHA256SUMS. It runs only in a run that builds a release's files, since nothing else uses the bundles.
- **Fuse**, which calls `fuse.yml` with the gems this run built, once they are built.
- **Release files**, which gathers what a release publishes in the artifact `release`, once every job above passed: the gems the run verified, its phone engines and extensions, the source gem, which it builds with them pinned in it, and the Lota app and fuser the Fuse jobs built and ran ([releasing.md](releasing.md)).
- **Release**, Cutter's workflow, which releases the run's commit when every other job passed and CHANGELOG.md lists something new, wherever trunk has moved since. It then dates the changelog on trunk and starts CI there, since a push with a run's token starts no workflow.
- **Pin the phone engines**, which pins what the release published in `ext/lota/phone/engines.txt` on trunk, and starts the quick gate there. The run stays green when it fails ([releasing.md](releasing.md)).

## Time limits

GitHub fails a step that runs past its `timeout-minutes`, and cancels a job that runs past the job's. Cutter's build cop blames a commit for a job that failed, never for one that was canceled. So in CI and the quick gate, and in the workflows they call, every step that runs a script or an action of the repository's has a limit, and so does the step that runs the tests in the Android emulator. A job's limit is at least 30 minutes more than its longest step's, so that a hung step reaches its own limit first, after the steps before it have had their time. A job that may fail without failing its run, as **Pin the phone engines** may, needs no limit on its steps.

A step's limit is well above the longest its step has taken, since a passing step that reaches it fails like a hung one. A step that downloads has at least 20 minutes, which covers the waits of `bin/retry` (below).

## Downloads

A download server that fails for a few minutes should fail no job, so a step that only fetches or installs something is tried again for about four minutes. A workflow's script runs it through `bin/retry`, and `test/tasks/workflow_downloads_test.rb` fails on one that doesn't, or on a build that does. The rake tasks that fetch sources wait as long themselves, as does a phone build that fetches Lota's engine. An action can't go through a script, so `.github/actions/mise` and each use of `msys2/setup-msys2` are steps written out again after a pause.

What builds or runs the thing a job tests is never tried again, since a second try would hide a fault that shows only now and then. So an outage of a few minutes can still fail a job during a download that such a command makes itself, with no command of its tool that fetches it first:

- `lota fuse`, and the fuser and Lota's app, which build with it, lock the game's gems and install Fledge with Bundler, without the waits above.
- `rake android:player` locks and installs its project's gems and Fledge the same way, and runs `fledge android project` and Gradle.
- `fledge build`, `fledge ios project`, and `fledge android project` download Ruby's runtimes and the app's gems with Fledge's waits, which are seconds.
- Gradle builds offline from a cache of an earlier run's downloads. A run with none, such as the first with a new version of Fledge, downloads as it builds.

`android-emulator-runner` both downloads the emulator and runs the tests in it, and running tests again until they pass would hide a flaky one. So a step before it downloads the emulator and its system image, with retries. The action still asks Google for what it installs, once.

These retry only as GitHub and Cutter wrote them: `actions/checkout` of Lota and of a game, the caches and artifacts, the container image of the no-compiler job, and the jobs of Cutter's workflows. An outage longer than four minutes fails the job, and the automatic revert runs it again (below).

## The gate jobs

The macOS runner's session is logged in, so the tests open real windows there as on your Mac. The Linux runners draw on Xvfb displays with Openbox, as LÖVE's own Linux CI runs Lövetest, and cache the libraries `rake dependencies` builds. The jobs start the displays themselves and name them in `LOTA_GATE_DISPLAYS`; without that, `rake` starts its own ([development.md](development.md)). Compiled objects come from ccache, which reuses one only when the compiler, its arguments, and every file it reads are the same.

`LOTA_GATE_DISPLAYS` gives each of the gate's lanes its own X display on Linux, in `tasks/gate.rake`'s order. The Linux gate starts one for each lane that opens windows ([parity.md](parity.md) says why a lane needs its own).

### When a lane hangs

GitHub ends a step that runs past its time and prints nothing about why. So the gate ends a hung lane itself, first, and each step that runs it has room for that. Each lane may run 47 minutes (`LOTA_GATE_LANE_TIMEOUT`, in seconds), and the macOS Gate step 70: before its lanes start, the gate builds for about three minutes, but for ten when a header every binding includes has changed and ccache misses each file that includes it, and its diagnosis takes up to about two. `Gate::LANE_TIMEOUT` in `tasks/gate.rb` keeps the arithmetic. The quick gate's lanes may run 20 minutes, and its step 50: before its lanes start, the quick gate builds the sanitized tree as well as the engine, which together have taken up to 22 minutes when that header changed. `quick-gate.yml` keeps that arithmetic.

While lanes run, the gate prints a line, stamped in UTC, as each check starts and ends, and every minute (`LOTA_GATE_HEARTBEAT`) names each check still running and how long it has run. A lane past its budget is diagnosed: the gate prints the check's output so far, every process under it as `ps` lists them, and a one-second stack sample of each, taken with `/usr/bin/sample` on macOS and with `eu-stack` or `gdb` on Linux where either is installed. Then it ends the check's process group and fails the check as TIMED OUT.

### Tools

CI installs every tool, Ruby among them, as a contributor does: mise installs what `mise.toml` pins (`.github/actions/mise`), and the action puts Ruby's folder first on the `PATH`. Ruby has both JITs on macOS and Linux, and each gate job's `test/parity/bench_games_test.rb` runs Lota under ZJIT and fails if it gets the interpreter. mise's installs are cached under a key of `mise.toml`'s hash, but mise itself, and MSYS2's base on Windows, download from GitHub's releases on every run.

## The gem's checks

The gate and the delivery jobs check the gem a game installs, not only the code that builds it ([packaging.md](design/packaging.md)).

`rake package:native` builds the precompiled gem for the platform it runs on (`tasks/native_gem.rb`). It carries the extension, the libraries it loads (frameworks on macOS, shared libraries on Linux, with their rpaths pointed into the gem), and a record of who wrote them under which licenses, by the REUSE Specification, written from `ext/lota/licenses.rb`. A library or source file that record does not name stops the build, and so does a gem `reuse lint` does not call compliant. OpenAL Soft's source archive goes into the gem, as its license asks.

`rake package:check` checks that the source gem's install stops with a message naming the precompiled gems, runs `reuse lint` on the precompiled gem's unpacked package, checks each source archive the record names, and loads the gem.

`rake package:install` builds the gem and delivers it, as `rake "package:deliver[path/to/gem]"` delivers a gem built elsewhere. It installs the gem into an empty `GEM_HOME`, runs `lota --version`, and runs `lota` on two games: one that opens a window and quits with a status of its own, and `test/lovetest/game`, which runs the translated Lövetest against LÖVE's expected images. Lövetest's run must run every test Lota translates, fail none, and skip exactly the tests the gate's own Lövetest test expects to skip on that system, where the window game first prints what only the machine knows, whether its renderer has GLSL 4 and whether it has an accelerometer or a gyroscope (`tasks/lovetest_delivery.rb`); the log gives Minitest's counts. Each run plays sound to OpenAL Soft's null backend, must end with its expected status and output, and must load Lota and its libraries only from the installed gem, never from the repository's `lib/`. Both tasks fail on any warning `gem build` prints. The Delivery jobs run `package:deliver` on a runner that builds nothing.

## Phones

`phones.yml` takes the steps of [the phone guide](../guide/phones.md) on Lota's sample game, `test/games/phone`. On macOS it builds the Xcode project with Fledge, builds it for the Simulator and for devices, Debug and Release, with signing off, archives it, and runs the game in an iPhone 17 Pro and an iPad Pro 13-inch (M5) Simulator. On Ubuntu 24.04 it builds the Gradle project with the NDK, builds a debug APK, a release APK, and an App Bundle, signs the release builds with a key made for the run, and runs the debug APK on `x86_64` emulators of Android 16 (API 36) and Android 13 (API 33), sending the game home and back. A game that prints, draws, plays its tone, saves a file, and quits with status 0 passes. In the Simulator it must then start again. Each emulator also runs Lota's app (`rake android:player`), which must be offered for the sample game zipped as a `.lota` in the Download folder, and play it from its `content://` URI, whether the app is showing its "no game" screen, not running, or left by an earlier game (`.github/phones/android_player.sh`). The Gradle build takes Gradle, the Android Gradle plugin, and what they depend on from a cache that trunk's last run with the same Gradle files saved, and runs offline, so Maven Central can be down. A new version of Fledge changes those files, and the first run with it downloads them. `test/tasks/phone_host_test.rb` checks the hosts against the engine: that the Activity loads every shared library the Android engine links, and has every method LÖVE's `src/common/android.cpp` calls on it.

CI boots only `x86_64` emulators and has no device, so nothing in CI runs the `arm64-v8a` build or a device build. Whether one of GitHub's arm64 runners can boot an arm64 emulator is not recorded here.

## The iOS kit

`ios-kit.yml` builds any Lota game's Xcode project from Lota's iOS host, for a game's own CI to call ([the phone guide](../guide/phones.md) shows the call). Its scripts are in `ipad/`. Lota's CI calls it on every full run for `test/games/winkit`, and through `ios-kit-caller.yml` for `test/games/sample_game` exactly as a game's CI would, with `uses: ./.github/workflows/ios-kit.yml` and `lota_ref: ${{ github.sha }}`, the workflow of the same commit. The two copies together take about two thirds of a full run's macOS minutes, so the second runs less often: in a run of CI that builds a release's files, and by hand. No other push runs it, since the winkit copy has just run the same workflow, and it has no schedule of its own. Nothing is released unless both kits pass.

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
- **SDL's accelerometer joystick is off.** SDL shows the accelerometer as a joystick on iOS, and LÖVE leaves it so. An early Lota crashed while a game read that joystick every frame, so the host sets `SDL_ACCELEROMETER_AS_JOYSTICK=0` unless the environment already sets it. A game reads the accelerometer through `Lota::Sensor`.
- **The audio session is ambient by default**, as a game's usually is: it mixes with other apps' audio, and the silent switch mutes it.

### What no run proves

No Simulator signs, installs over a cable, reads a real accelerometer, or plays through a speaker. Whether the device build signs, installs, runs at the device's frame rate, sounds right, and honours the silent switch is found out on a device, and the playtest questions the kit carries ask about it.

## Fuse

`fuse.yml` checks `lota fuse` ([packaging.md](design/packaging.md)) on a runner of each of the five platforms. It installs the gem this CI run built, and fuses four games with the checkout's `lota fuse`: `test/games/fuse`, with no Gemfile; `test/games/fuse_gems`, whose lockfile locks an older gem than its Gemfile allows; `test/games/fuse_path_gems`, whose Gemfile names a gem in a folder of the game by path, and another in its `development` group, which the app must leave out; and `test/games/fuse_native`, which asks for a C extension. It unpacks each app under a folder whose name has a space, runs it with no Ruby on its `PATH`, and checks with `.github/fuse_check.rb` that it quit with 3, ran fused, saved under its identity alone, played a sound, and printed what only its gems print. Beside them it builds the fuser, as `rake fuser` builds it, whose program, given `--build`, a `.lota` of `test/games/fuser`, and only the system's own `PATH`, makes that game into an app through `fledge build --from`; the app is checked and run as a fused game is, both apps' seals are checked on macOS, and the fuser's own archives are kept as the artifact `fuser-PLATFORM`, which a release publishes. It builds Lota's app too, as `rake player` builds it: given a `.lota` of `test/games/fuser` and no Ruby on its `PATH`, the app must play it unfused and save under Lota's folder, as `lota` saves; given nothing, it must still show its no-game screen ten seconds on, on macOS and Linux; and `fledge build --from` makes that game into an app from a copy of it, which is checked and run as a fused game is. Its archives are kept as the artifact `player-PLATFORM`, which a release publishes too. `test/games/fuse` also opens a window and draws the screen Lövetest's captureScreenshot test captures, with Lövetest's logo and font, and saves a screenshot of it, which the check compares with Lövetest's expected image by Lövetest's rule (`tasks/lovetest_image.rb`). It draws with Metal on macOS, and on Mesa's llvmpipe on Linux, under Xvfb with Openbox, and on Windows, where Mesa's `opengl32.dll` from MSYS2 goes beside the app's program once the app is built. A job of its own fuses `fuse_native` in Ruby's Debian image, which has no compiler, and checks that `lota fuse` fails and says what to install. Linux runs on Ubuntu 24.04, since Fledge's Linux runtime needs glibc 2.39.

Run by hand, it fuses another public game instead (`game_repository`, `game_ref`, `game_path`), and on x64 Windows runs the app for up to 50 seconds on llvmpipe, keeping what it printed and screenshots of the desktop.

## Keeping trunk green

A commit the pre-push checks let through can still break a full run, and a full run takes an hour or more and holds every commit pushed while the run before it went on. Waiting for someone to bisect leaves trunk red for everyone meanwhile, so CI reverts instead, by the automatic revert.

### The automatic revert

`.github/workflows/revert.yml` runs `bin/auto-revert` on a red full run or a red quick gate run on trunk, and on a quick gate run that passed (`tasks/auto_revert.rb`). The quick gate judges each commit within minutes, so a commit it finds broken is reverted alone, long before the full run's verdict on its batch:

- On the run's first failed attempt, it runs the failed jobs again, so a flaky test cannot revert a good commit. When they pass, nothing more happens. A push never replaces a rerun on trunk ("What runs on a push").
- A red quick gate run waits for the commit before it that has a quick gate run of its own, when that run has failed or not finished, since its red may be only what that commit brought. When that commit is reverted, the revert lands after the waiting commit, whose verdict then asks for nothing; when its run passes, that run hands the waiting one back, and the waiting commit is judged then.
- When every error of a later attempt is an outage, it runs the failed jobs again up to the third attempt, and after that tells people and reverts nothing.
- When the failed jobs fail again, it reverts every commit since the last commit whose run of the same workflow passed, the whole batch the run brought in, since nothing tells which of them broke trunk. It reverts them in one commit, on top of trunk as it is then, and pushes it without force, rebasing and trying again when trunk moves first, unless what moved it is a revert of one of the same commits, by another verdict: then it stops. That is what keeps two revert runs at once from reverting a commit twice, so they share no concurrency group, in which a run waiting its turn would be cancelled by the next. The commit's message names the run, the jobs that failed twice, and each commit, and its trailers are `Reverts` (the commits), `Red-run`, `Red-jobs`, and `Red-before-green: none (revert)`. A push GitHub's token makes starts no workflow, so it then starts CI and the quick gate on trunk by hand.
- The revert commit is the notice: its message names the red run, the jobs that failed twice, and each reverted commit with its author, and the revert run's summary repeats it. It opens no issue and writes no comment.
- It never reverts a revert, which could put back what broke trunk and loop, and never CI's release bookkeeping ([releasing.md](releasing.md)), which it leaves out of the batch. A run where only the release's jobs failed, **Release** or **Pin the phone engines**, tells people and reverts nothing, and runs nothing again: a release that could not tag or publish says nothing about the commits the run proved, and running the release job again is someone's choice. It reverts nothing when trunk already holds a fix: a later commit whose run passed, or a later revert, whose own run judges what is left. A merge, more than 30 commits, a history that reaches no green commit, a revert that does not apply, or one that would change a file in `.github/workflows`, which GitHub never lets a workflow's own token push, goes to a person: it reverts nothing, and fails with the run, the jobs, and each commit and its author in its summary.

Run by hand, with the id of a run on any branch, it does the same for that run. As a dry run, the default, it starts no run on the revert, so it rehearses on a branch:

```sh
gh workflow run revert.yml --ref experiment/revert -f run_id=RUN_ID -f dry_run=true
```

### The build cop's reports

`.github/workflows/build-cop.yml` runs [Cutter](https://github.com/setdef/Cutter)'s build cop after each run of CI and of the quick gate on trunk. It reads the same red runs as the automatic revert and changes nothing: its run's summary says what it would run again, bisect, or revert, by [Cutter's rules](https://github.com/setdef/Cutter/blob/v0.10.21/docs/reference/build-cop.md). Only the automatic revert acts. To compare the two on a red run, open the newest runs of **Build cop** and of **Revert a red trunk** in the Actions tab.

### What counts as an outage

An outage is a download or a runner breaking, such as a curl failure, an HTTP 5xx, or a lost runner. `JobLogs::OUTAGE` in `tasks/job_logs.rb` lists the error lines that show one. The list includes "timed out after", which is also how GitHub reports a step of a workflow's script that ran past its limit. So when such a step hangs and its log reports no other error, the automatic revert runs the job again and then tells people, and only the build cop's report names a commit. A lane that the gate ends itself (["When a lane hangs"](#when-a-lane-hangs)) is the code's, and so is a hung step of a local action, which GitHub reports in other words. A job GitHub cancelled before any of its steps ran has no log, so its check run's failure annotations stand in for one. When GitHub is short of macOS runners, it cancels a job that no runner took within 15 minutes ("The job was not acquired by Runner of type hosted even after multiple attempts"), and that is an outage. A job cancelled for any other reason, or with no reason given, is not. An Android system image that arrived as a zip `sdkmanager` cannot open (`JobLogs::BROKEN_DOWNLOAD`) leaves only its step's exit status as an error, so in that job's log the exit status counts as the outage's too.

A macOS runner's GPU can hang under the reference love, which then draws black frames to the end of its run, so a parity test compares Lota with them and fails on an innocent commit. A gate check whose every failing test is a parity test whose reference love's Metal watch ([parity.md](parity.md)) reported a GPU hang (`JobLogs::GPU_HANG`) failed on the runner, and in a job whose every failed check did, those checks' errors and the step's exit status count as the outage's. A commit that breaks Lota's drawing fails with the reference's GPU fine, or with only Lota's hung, and is the code's.

A Gradle build can stop because Maven Central answered that it lacked modules it holds: on 2026-11-19 it said so to GitHub's runners for every module Gradle asked it for, the 40 modules in 28 groups that the Android Gradle plugin and its other modules on Google's repository name, so the phone build stopped in ten seconds, alike in two runs an hour and a half apart, and passed unchanged two hours later. Gradle then says "Could not find", as it does for a dependency a commit got wrong, so a Gradle build counts as an outage, and its step's exit status as the outage's, only when every cause in its report is a module no repository had, Maven Central among those searched, that every path requiring it reaches through a module Gradle resolved, whose published metadata names it, and when the missing modules are of three groups or more (`JobLogs.unanswered`). A module the build names itself, such as one whose version a commit mistyped, is required by the project alone and is the code's; so are missing modules of fewer than three groups, as a wrong version forced on one module would be, and modules Maven Central was never searched for, as in a build that stopped naming it.

Each job's log is judged alone, so one job's outage never excuses another job's failure.
