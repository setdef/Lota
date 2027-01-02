<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Developing Lota

This page is for you if you build Lota from source, change it, or run its checks. To make a game with Lota, start with the [README](../../README.md) instead.

Lota runs LÖVE's C++ engine under Ruby, so a change can break in Ruby, in C++, in the build of LÖVE's engine, or in how a game behaves next to LÖVE. Lota's checks cover all four, and they take a while. This page gets you a working clone, names the few commands you run, and says what CI does after you push.

## Get the source

Clone with submodules, then run `bin/setup`:

```sh
git clone --recurse-submodules https://github.com/setdef/Lota.git
cd Lota
bin/setup
```

The submodules hold what Lota builds against. `vendor/love` is LÖVE's source at the commit Lota pins. `vendor/love-apple-dependencies` holds the prebuilt libraries LÖVE links on macOS, and `vendor/love-appimage-source` the Makefile LÖVE's Linux CI builds its libraries with.

`bin/setup` needs [mise](https://mise.jdx.dev). It does the rest:

- It installs the tools `mise.toml` pins: Ruby, CMake, Ninja, ccache, clang-format, clang-tidy, the REUSE tool, actionlint, shellcheck, Cutter's command line, Alibi, CrossLint, Conveyance, Poka-Yoke Mutation, and on Linux patchelf.
- Among them is Ruby, which mise downloads from the releases of [outfit-rb/builds](https://github.com/outfit-rb/builds), and compiles nothing. It checks each download against the SHA-256 in `mise.lock`. Lota's lockfile needs mise 2026.12.2 or newer.
- It runs `bundle install`, which puts the gems in the checkout's own `vendor/bundle` rather than in the Ruby's gem folder, which every checkout using that Ruby shares. Then it runs `rake sources:fetch`, which downloads the source archives the precompiled gem carries, such as OpenAL Soft's, into `vendor/sources`, and keeps each only if its SHA-256 matches `ext/lota/licenses.rb`. On Linux it also downloads the release of each library LÖVE's Makefile builds. On Linux and macOS the downloads go into one cache that every checkout on the computer shares, `lota/sources` in `XDG_CACHE_HOME` (or `~/.cache`), one fetch at a time, and each checkout links them in file by file. The gate runs `sources:fetch` first, so it downloads only what no checkout here has fetched yet.
- It installs pre-commit's hook, which checks that `Gemfile.lock` matches the `Gemfile` when you commit a change to either, and Lota's pre-push hook (below), and writes the API documentation into `tmp/rdoc`. With `CI=true`, as on a CI runner or a build machine that only runs the checks, it skips pre-commit's hooks and the documentation.

### Ubuntu's packages on Linux

On Linux, Lota needs the Ubuntu packages that `tasks/apt/build.txt` lists, which LÖVE's Linux CI installs too: the headers SDL and OpenAL Soft build against, and the X server and window manager the tests open windows on. When they're installed, Lota uses them. On a Linux without dpkg, such as Fedora, `bin/setup` counts them as installed when pkg-config finds every module, and the `PATH` has every program, that `tasks/linux_packages/computer.rb` lists. Lota builds on Fedora, but `rake push_check` fails there, since Fedora's `libasan.so` is a linker script, which the loader can't preload into the sanitized tests.

When some are missing, `bin/setup` downloads copies and unpacks them in your home, so you don't need root. It never runs `sudo` itself. It prints the `sudo apt-get install` command too, in case you'd rather install them; after you do, run `bin/setup` again and the checkout uses those. The copies need an x86_64 computer with glibc 2.35 or newer, a C and C++ compiler, Git, and curl. On any other computer, `bin/setup` stops when packages are missing, and lists them.

The copies are Ubuntu 22.04's packages, which Lota's Linux gems are built with. `tasks/apt/jammy.lock` pins each by its SHA-256, and `bin/setup` keeps none that differs. They go into `lota/packages` in `XDG_CACHE_HOME` (or `~/.cache`), which every checkout shares, and `bin/setup` prints how much it downloads and how much that takes there before it starts. When the lock changes, the copies go into a folder beside the older ones, so delete the older folder once no checkout uses it.

mise adds the copies to the environment of what it runs, from `vendor/packages`, so run Lota's tools through it: in a shell with [mise activated](https://mise.jdx.dev/getting-started.html), or as `mise x -- bundle exec rake test`. A compiler you start any other way doesn't find them.

After you change a list in `tasks/apt`, or to take Ubuntu's later fixes, write the lock again on any Ubuntu computer, without root, naming a time that [Ubuntu's snapshot service](https://snapshot.ubuntu.com) has:

```sh
bin/apt-packages lock 20261220T000000Z build display
```

## Moving Ruby's pin

`mise.toml` pins one release of outfit-rb/builds, the one that Fledge's `runtime/sources.yml` names at `Lota::Fuse::FLEDGE_REF`, so move the two together. Move with them the release that the README, `README.rdoc`, the Windows guide, the `lota-gamedev` skill, and the changelog's Unreleased section tell developers to install a game's gems with, and the version of its Bundler, which the README, the changelog, and `.github/app_gem.sh` have. Then write the lockfile again, rather than edit it by hand, on macOS or Linux, and commit it with `mise.toml` and `.mise/locks/`:

```sh
mise install uv
mise lock
```

`mise lock` records what each Python tool depends on, in `.mise/locks/`, only when uv is installed; without them, the next `mise install` adds them and leaves the checkout changed. On Windows, mise would lock pre-commit, which Windows never installs, from another source.

`Gemfile.lock`, and the lockfiles of the games in `test/games`, list after `BUNDLED WITH` the Bundler that comes with the pinned Ruby, so that `bin/setup` and CI download no other. A test fails when one lists another. To move them, first run `gem install bundler -v VERSION`: Bundler takes the checksum of itself in `Gemfile.lock` from that installed gem, and drops the line without it. Then run `bundle update --bundler=VERSION` in the checkout, and in each folder of `test/games` that has a `Gemfile.lock`. Take the checksum line back out of those games' lockfiles, since a game's developer with Ruby's Bundler alone has none.

`mise.lock` gets the URL and SHA-256 of each tool's download for the platforms `lockfile_platforms` lists in `mise.toml`. On ARM64 Linux, Ruby is the release's opt-in ruby, which runs with glibc 2.28, since the default one needs 2.39 and Lota's gem for that platform is built on Ubuntu 22.04.

`lib/lota/fuse/fledge.lock` pins the same Fledge for the builds of Lota's own apps, the fuser among them ([packaging.md](design/packaging.md#the-apps-that-lota-builds)): it is the `Gemfile.lock` of a bundle of the one gem `fledge`, with a checksum for each platform Lota has a gem for. When you move `FLEDGE_REF`, write it again in an empty folder, compare its checksums with those in the release's `SHA256SUMS`, and copy it here without its `BUNDLED WITH` section, its line for Bundler, and the platforms Lota has no gem for:

```sh
printf 'source "https://rubygems.org"\ngem "fledge", "VERSION"\n' > Gemfile
bundle lock --add-checksums --add-platform arm64-darwin x86_64-linux-gnu aarch64-linux-gnu x64-mingw-ucrt aarch64-mingw-ucrt
```

With `BUNDLED WITH`, each developer's Bundler would first install the Bundler it names.

## The commands you run

### While you work: `rake test:unit`, and one test at a time

```sh
bundle exec rake test:unit
```

The unit tests run in a few seconds with nothing built: no engine, no extension, no display. A unit test loads no native extension, starts no process, opens no socket, and never sleeps, so it takes milliseconds. `rake test:unit` runs under a guard (`test/unit_guard.rb`) that fails any test that does one of those, and says so. `UNIT_TESTS` in `tasks/test_suites.rb` lists the files whose tests are all unit tests; every other test is an integration test, which needs the build, a process of its own, or the machine's window and sound.

To run one file, or a few, name them in `TEST`, separated by commas, and pick tests by name with `N`, a name or a `/regular expression/`:

```sh
bundle exec rake test:unit TEST=test/tasks/changelog_test.rb
bundle exec rake test:unit TEST=test/tasks/changelog_test.rb N=/breaking/
bundle exec rake test TEST=test/native/font_test.rb N=test_a_size_is_cut_to_a_whole_number
```

Every test task reads `TEST` and `N`. A name in `TEST` that matches no file stops the task, rather than run nothing and pass. `rake test` builds what is out of date first, which takes a second or two when nothing changed; `rake test:unit` builds nothing.

A process runs many tests, in random order, and they share its window, its environment, and the engine's settings. A test that leaves any of these changed fails, and its message says what it was and what it is. Put it back in the test's `teardown`. LÖVE can't change some things back, such as the window's icon, so a test that changes one of those runs in a process of its own: name it to `OwnProcess` (`test/own_process.rb`). `test/shared_state.rb` lists what is checked. When Lota gets another setting that tests share, add it there.

### The rest of the tests: `rake test:at_once`

```sh
bundle exec rake test:at_once
```

`rake test:at_once` runs the tests that `rake test` runs in several processes at once, native ones too. It leaves out the unit tests, which `rake test:unit` runs. Each process takes a batch of files. As many run at once as the computer has cores and gigabytes of free memory, and at most 24; `LOTA_JOBS` sets another number. When it ends, it names the slowest processes. A file that would keep its process running after the others end is shared among several, by `AtOnce::SLICES` in `tasks/at_once.rb`, so when a file has become that slow, add it there.

When a process crashes, `rake test:at_once` prints everything it printed. The last test it names was running. Ruby's report follows, whose "C level backtrace" is the stack of the thread that crashed. On macOS and Linux, a `thread_runner` in it means one of LÖVE's threads, such as the one that decodes video, and the functions above it say which. On macOS, the function that crashed can be missing, and its caller comes first. When a frame there is in a library of the system's that has no file, such as `libsystem_c.dylib`, every later line can be a bare address, so the report doesn't say which thread crashed. Windows can't name Lota's functions, and on ARM64 Ruby's report there has none of the thread's frames, so on Windows read the line above the report, which starts with `Exception`. It has the library whose code crashed, the offset of the crash in that library, and the thread's name. On Linux, a line with only an address can be code the kernel maps into the process with no file, such as the code a signal's handler returns through on ARM64. The report is hundreds of lines long, so keep the whole of it when you save a run's output.

It leaves these to CI:

- `test/tasks/sanitized_suite_test.rb`, which runs the sanitized suite, for minutes.
- On macOS, the tests that move the pointer, take the keyboard focus, fill the screen, or replace what you copied. `tasks/mac_desktop.rb` lists each one with its reason.
- On Windows, the tests that do any of those (`tasks/windows_desktop.rb`), and those that Windows never runs ([windows.md](windows.md)).

On Linux each process opens its windows on an X display of its own, even when you have a desktop, so nothing else is left out there. On macOS and Windows the windows open on your desktop, behind the program you're using.

### What no test runs: `rake coverage`

```sh
bundle exec rake coverage
```

`rake coverage` runs the unit tests and `rake test:at_once`, and records each line and branch of Lota's Ruby that they run, in every process they start. Then it fails if they miss more of a file than its floor allows, and names the lines:

```
❌ coverage: the tests miss code that they have to run:
  lib/lota/cli.rb misses lines 54, 55 (0 allowed)
  lib/lota/cli.rb misses branches 54 (when) (0 allowed)
```

Write a test that runs them, or delete the code if nothing needs it. `tmp/coverage/report/index.html` shows every file, with what it misses marked, and `rake coverage:report` lists the files that miss the most first. That task and `rake coverage:check` read the last recorded run, without running the tests again.

The floors are in `.config/coverage/`, a file for each system, since each has code that only it runs. They list how many lines and branches of each file the tests may miss. A file that isn't listed may miss none, so every line and branch of a new file has to be tested. The numbers only go down:

- When your tests cover more, run `rake coverage:raise` on that system and commit what it writes.
- `rake "coverage:floors[OLD..NEW]"` fails when a commit lets a file miss more than before.
- When you move a file that has a floor, move its entry to the new path by hand. The check follows a move that git sees as a rename.

CI checks the floors after you push, in the gate on Linux and macOS and in the Windows checks, and the checks before a push don't. CI runs more tests than `rake coverage` does, such as those that take the pointer and `test/tasks/sanitized_suite_test.rb`, so a line that only those tests run passes in CI and counts as missed by `rake coverage`. Test such a line in a test that `rake coverage` runs too, so that `rake coverage` passes on a checkout that nobody has changed, and what it reports comes from your change.

The count takes in every Ruby file git knows, except those in `test/`, `vendor/`, and `doc/`: `lib/`, `exe/`, `ext/`, `tasks/`, `ipad/`, `.github/`, `bin/`, and the `Rakefile`. A file that no process loads misses all it has. `rake lint:alibi` fails for a SimpleCov comment that takes code out of the count ([below](#switching-a-check-off)). Three kinds of code need care, because Ruby doesn't count them:

- **Code that runs in a Ractor.** Ruby counts only what the main Ractor runs, so put the code in a method, and test that method on the main Ractor too.
- **Code evaluated from a String,** as `ext/lota/bindings.rb` is. It misses every line, though the tests read it.
- **Code in a process that is killed or calls `exec`.** The process writes its record as it exits.

A test that gives a program another `RUBYOPT` passes it through `CoverageRecorder.rubyopt` (`test/coverage_recorder.rb`), so that the program is still recorded.

### What the tests miss: `rake mutation`

```sh
bundle exec rake "mutation[lib/lota/default_callbacks.rb]"
```

Coverage says that a test runs a line, not that any test would notice if the line were wrong. `rake mutation` runs [Poka-Yoke Mutation](https://github.com/setdef/PokaYokeMutation), `pym`, which changes the code of the files you name, one defect at a time, and runs the tests that reach each change. When none fails, that is a miss, and `pym` prints it:

```
[FalselyAccepted] BlockStatement
lib/lota/default_callbacks.rb:202:7
-         Audio.stop if Native::Audio.open?
+         nil if Native::Audio.open?
```

Run it over the file you're changing, and separate several with commas. Without a file, it changes all of `lib/`, which takes about 40 minutes on 24 threads, and hours on fewer. `reports/mutation/mutation.html` shows every change in its place in the code. `bin/setup` installs `pym`, on x86_64 Linux and on Macs with Apple silicon. On Linux, each of its processes opens its windows on an X display of its own. On macOS they open on your desktop, so run it there when nobody is using the computer.

Answer each miss in one of these ways, the first that fits:

- Take out the code, if nothing needs it.
- Write a test that fails with the change, or make one stricter.
- Accept the change with a [permit](https://github.com/setdef/PokaYokeMutation/blob/v0.4.1/docs/reference/deviation-permit-comments.md), a comment that gives the reason, when the changed code does the same, or no game could tell the difference.

`andon` in `.config/pym/config.kdl` is the highest miss rate, in percent, that a run over all of `lib/` may have, and it only goes down. A run over the files you name has no limit. `rake mutation:limit`, which CI's quick gate runs on every push, fails when the limit is higher than a commit had it, or gone. `pym` compares a run with the limit and with nothing else, so the task reads the file's history, which takes a full clone.

`.config/pym/config.kdl` says which files and tests take part: every file of `lib/` and every test, but those that `Mutation::Scope` in `tasks/mutation.rb` lists, each with why it has to stay out. What stays out only shrinks, so `test/tasks/mutation_test.rb` fails when the configuration leaves out anything else, has an option that narrows the verification, such as `permit` or `ignore-static`, or when a permit in `lib/` gives no reason. To leave something out, add it to `Mutation::Scope` with its reason, and to the configuration. `pym` can change the code only in the processes that it starts itself, so a test that runs a game or a program of its own never fails for a change, and code that only such tests run is a miss (`NoControls`). Test that code in the test's own process too. `test/mutation_process.rb` lists the single tests that can't take part, each with why, and gives each process a home and a display to itself.

### Before every push: `rake push_check`

```sh
bundle exec rake push_check
```

`rake push_check` is what the pre-push hook (below) runs, over the commits you have not pushed, or over the commits of a range you name as `git rev-list` takes it, `rake "push_check[OLD..NEW]"`. It's the same on Linux, macOS, and Windows.

The checks are a smoke tier: in about a minute, they show that your commits didn't break Lota outright. CI runs everything else after the push, the rest of the tests, the coverage floors, the parity games, the sanitized suite, clang-tidy, and the checks of the packaged gem among it.

First it builds what the tests load, as `rake sources:fetch` and `rake compile` do. That takes seconds when little changed, and many minutes on a computer that has never built Lota, so the build has an hour before `rake push_check` ends it as hung. On Windows, run it, or push, from a UCRT64 shell, whose `PATH` has the compiler ([windows.md](windows.md)).

It runs these checks at once. `rake test:smoke:built` and `rake rbs:parity:built` read what the build makes, so they start once it ends. The others start with the build, so they cost a push little time beyond the build's:

- RuboCop, `rake rubocop:changed`, over the files the commits change, or over every file git knows when they change RuboCop's settings, Lota's own cops, or the gems RuboCop runs on;
- the unit tests;
- `rake test:smoke:built`, once the build ends, which runs the test files that the commits add or change, and `test/native/readme_games_test.rb`, which runs the README's games with `lota`, so Lota loads, opens a window, and runs a game. It also runs the tests that compare a list, or what a walk of the files finds, with Lota's files, such as the reference's test and the source gem's, whatever the commits change. `AtOnce::SMOKE_TESTS` and `AtOnce::LISTING_TESTS` in `tasks/at_once.rb` list the files that always run; add one only if the checks still take about a minute with it. Like `rake test:at_once` (above), it never runs `test/tasks/sanitized_suite_test.rb`, or a test that would take your keyboard, pointer, or focus. It runs neither the parity games nor the sanitized tests;
- the licensing check, `rake reuse:changed`, over the files the commits change, or `rake reuse:lint`, over every file git knows, when they change `REUSE.toml`, `LICENSES/`, or `tasks/ruby_header.rb`. It also fails a Ruby file whose header `rake reuse:normalize_ruby` would rewrite;
- `rake lint:alibi`, which fails a check switched off with no alibi ([below](#switching-a-check-off));
- `rake lint:crosslint`, which fails files that no longer relate as `.config/crosslint/` says ([below](#how-files-relate));
- `rake lint:cutter`, which runs [Cutter](https://github.com/setdef/Cutter)'s `cutter lint` over `CHANGELOG.md`, `.config/cutter.yml`, the files that state Lota's version, and the workflows, by the rules that Cutter releases by ([releasing.md](releasing.md));
- Steep over Lota's code, and RBS over the signatures that a game's developer gets (`rake rbs:public`), when they change `lib/`, `sig/`, `Steepfile`, or `Gemfile.lock`;
- `rake rbs:parity:built`, once the build ends, when they change `lib/`, `sig/`, `ext/`, or what writes the bindings, which fails a method that has no signature, a signature that has no method, and a signature on the wrong side of `sig/_internal/` ([public-surface.md](design/public-surface.md)). `rake rbs:parity` builds first, and then runs the same check;
- `rake lint:conveyance`, when they change `lib/`, `sig/`, `.rdoc_options`, `.config/conveyance/`, or the pins in `mise.toml` or `mise.lock`, which fails a doc comment that isn't on its signature ([below](#where-doc-comments-go));
- `rake rdoc:coverage`, when they change the Ruby in `lib/`, `sig/`, `.rdoc_options`, or `README.rdoc`, which fails a public class, module, constant, attribute, or method without documentation;
- RubyCritic, `rake rubycritic`, when they change `lib/`, `sig/`, its settings, or `Gemfile.lock`;
- `rake lint:workflows`, when they change `.github/workflows/` or `.github/actions/`, which runs actionlint and ShellCheck;
- `rake api:check`, when they change `sig/` outside of `sig/_internal/`, or `CHANGELOG.md`, which fails a break of the public API that the changelog doesn't mark ([releasing.md](releasing.md)). In a clone that lacks the tags of the last two releases, it fetches the releases' tags from GitHub first;
- `rake release:ruby`, when they change `lib/lota/version.rb` or `mise.lock`, which keeps 1.0.0 off a preview of Ruby ([releasing.md](releasing.md#100));
- `rake bindings:check` and `rake engine:sources:check`, when they change a file that `rake bindings:generate` or `rake engine:sources` writes, or what either writes from. Each says which of the two puts it right;
- `rake red_before_green:apart` over the commits, which is `red_before_green:unit` (below) in a checkout of its own, since it puts each commit's parent's code where it runs;
- `rake coverage:floors`, when they change `.config/coverage/`, which fails a floor that allows more misses than before ([above](#what-no-test-runs-rake-coverage));
- `rake cpp:format`, when they change Lota's C++ under `ext/`, written or generated, the binding generator in `tasks/bindings/`, clang-format's or clang-tidy's settings, or the tasks that run those checks;

`rake push_check` prints what the build and each check printed and how long each took as it ends. A check that fails doesn't stop the others, so one run shows you all of your faults. When the build fails, the checks that load what it makes don't run. The tests, the licensing check, Alibi, CrossLint, and Cutter's check run whatever the commits change.

Every check runs to its end, on a busy computer too. The build and the checks together should take about 60 seconds on a computer that has built Lota. The last lines list how long each check took, the slowest first, and say when they took longer than that together. Being slow never stops a push. When the computer isn't busy with other work, fix the slow check, or leave it to CI, as work of its own.

`rake push_check` takes a check for hung when it still runs 10 minutes after the build, ends it, and fails with what the check had printed. While the tests run, it prints the files it is running every ten seconds, so the last of those lines has the file that hangs.

### CI's first verdict: `rake quick_gate`

```sh
bundle exec rake quick_gate
```

`rake quick_gate` runs the quick gate, which CI runs on every push to trunk (below). It builds what changed, then runs every check that takes seconds and a slice of each slow one, in parallel lanes. It leaves out the tests that run a whole game in a process of their own, most of the parity games, the generator's later runs over all of LÖVE, and most of the sanitized suite. Of clang-tidy, which takes minutes over all of Lota's C++, it runs only `rake cpp:tidy:platform`, over the sources only your system compiles, such as the Objective-C++ that only macOS's clang-tidy can read; on CI, a job beside it runs `cpp:tidy` over the rest when the push changes what clang-tidy reads. `QUICK_LEAVES_OUT` and `QUICK_KEEPS` in `tasks/test_suites.rb` name them, test by test. When you add or rename a slow test, update those lists; `test/tasks/rake_tasks_test.rb` fails when a name in them stops naming a test.

### The gate: `rake`

```sh
bundle exec rake
```

`bundle exec rake` is the gate, and it must pass with no errors and no warnings. It builds LÖVE's engine and Lota's extension, runs the tests (the native ones a second time under AddressSanitizer and UndefinedBehaviorSanitizer), the parity harness, RuboCop, RubyCritic, Steep, the signature and RDoc checks, REUSE, clang-format, clang-tidy, Cutter's check, Alibi, CrossLint, Conveyance, and the package checks. Once every test has run, it checks the coverage floors ([above](#what-no-test-runs-rake-coverage)). `bundle exec rake rubocop:autocorrect_all` first saves a round trip.

The checks run at once, in lanes (`tasks/gate.rake`). Each check's output prints whole when it ends, and the gate closes with a table of how long each check took. `LOTA_GATE_JOBS=1` runs them one after another.

Within a check, each build and clang-tidy runs `LOTA_JOBS` processes at once, a whole number you set. Without it, they run one for each core this process may use, fewer where a Linux cgroup, as in a container or on a CI runner, gives it less CPU time or less than 1 GB of memory for each, and fewer where the computer has less memory available than 2 GB for each, since a compiler at the engine's largest source takes a gigabyte or more. It reads that from `MemAvailable` in `/proc/meminfo` on Linux, from `MemFree` there on Windows under MSYS2, which has no `MemAvailable`, from `vm_stat`'s free, inactive, and speculative pages on macOS, and from PowerShell's `FreePhysicalMemory` on Windows without MSYS2's Ruby; where it can read none of these, only the cores and the cgroup limit it. `rake` hands the count to CMake's builds as `CMAKE_BUILD_PARALLEL_LEVEL`, unless you set that yourself, and to the Makefile LÖVE's Linux libraries build with. The lanes run side by side, so while one lane builds the sanitized extension another runs clang-tidy, each with that many processes, and each clang-tidy takes some 600 MB. On a computer that runs several checkouts' checks at once, set `LOTA_JOBS` to each one's share of the cores and memory. `bash .github/windows_checks.sh` takes the same count for its builds.

CI runs the gate on trunk after you push, so don't run it before one, and don't wait on it before you start the next change.

### On a computer with no desktop

On Linux, the tests open their windows on X displays, one for each of the gate's lanes (`LOTA_GATE_DISPLAYS`). When `rake` runs a task that opens windows, such as the gate, `quick_gate`, `red_before_green`, or `test`, and nothing gives it displays, it starts four of its own, or for `test:at_once` one for each process it runs at once, and runs again inside them: Xvfb with Openbox, the first free displays from `:300` up, so checks running at once on one computer never share one. It ends them when it ends, however it ends. So `bundle exec rake` and `rake quick_gate` need nothing set up for them on a headless machine, a CI runner, or a container, beyond the packages `bin/setup` checks for or unpacks. CI's Linux jobs start their own displays and set `LOTA_GATE_DISPLAYS`, and `rake` uses those.

Inside its displays `rake` also sets what the checks need with no desktop, unless you set it first: `LP_PERF=no_rast_linear`, because Mesa's llvmpipe after 24.0.5 reads the wrong uniform elements in its linear rasterizer; `LOTA_PARITY_CACHE=0`, as on CI; a desktop input lock of the run's own, kept quiet; and a session bus where there is none. Unless the displays draw with Vulkan, it runs under `bwrap`, where installed, with Vulkan's drivers hidden, since Vulkan cannot present on Xvfb.

`LOTA_HEADLESS=1` starts the displays even on a desktop, so no window opens there, and `LOTA_HEADLESS=0` never starts them. `LOTA_GATE_GPU` chooses where they draw: `off` is Xvfb on llvmpipe, as on CI; `opengl` gives each display a weston of its own, whose headless backend renders on the GPU at `/dev/dri/renderD128`, with a rootful Xwayland in it as the X display; `vulkan` does the same with Vulkan visible. The GPU modes need weston, Xwayland, glxinfo, and for `vulkan` vulkaninfo, and fall back, saying why, to Xvfb, or from `vulkan` to `opengl` when the GPU has no Vulkan driver.

### Checking Lota on a Linux GPU

CI draws with Mesa's llvmpipe, and a game's player draws with a GPU's driver, which can round a line's pixel another way or lack a pixel format. To check Lota against LÖVE on a Linux computer's GPU, run these, with `LOTA_GATE_GPU=vulkan` and again with `LOTA_GATE_GPU=opengl`:

```sh
export LOTA_GATE_GPU=vulkan
LOTA_JOBS=4 bundle exec rake test:at_once TEST='test/native/**/*_test.rb,test/lovetest/**/*_test.rb'
bundle exec rake test:parity
bundle exec rake reference:lovetest
```

The first runs Lota's native tests and its translation of Lövetest, the second the [parity games](parity.md), and the third Lövetest itself in LÖVE. None of them needs a desktop or a login (below). Each says where it draws as it starts, such as `headless: displays :300 :301 :302 :303 (GPU: vulkan)`. A run that says `GPU: off` or, when you asked for `vulkan`, `GPU: opengl`, didn't check what you asked for, and the lines before it say why.

When a test fails on the GPU, run it with `LOTA_GATE_GPU=off LOTA_HEADLESS=1` to see whether the GPU has a part in it. Then run it in LÖVE: a test of Lövetest's that fails in `rake reference:lovetest` too, or a picture LÖVE draws as Lota does, is the driver's difference, not Lota's. [upstream/023.md](upstream/023.md) lists the two tests of Lövetest's that fail so.

### The Windows checks, on a Windows computer of your own

The gate has only ever run on macOS and Linux, and Windows has checks of its own outside it ([windows.md](windows.md)), which CI runs after you push; the pre-push hook runs on Windows as it does elsewhere, and none of them. A change to the native code, the build, or anything of Windows' own can break there alone. If you have a Windows computer, you can run Lota's Windows checks there while you work on such a change. They aren't part of what a push waits for. Install [mise](https://mise.jdx.dev) and run `bin/setup.ps1` from PowerShell, which does what `bin/setup` does there: it installs the tools `mise.toml` pins that the checks use, Ruby among them, and the MSYS2 packages ([windows.md](windows.md) lists them). Then, from the checkout's root, in a UCRT64 shell on the computer's desktop, run:

```sh
bash .github/windows_checks.sh
```

It takes CI's Windows steps for x64: it builds LÖVE's libraries, the engine, and the extensions, checks their warnings, the C++ only Windows compiles with clang-tidy, and their DLLs, opens a window, and runs the tests with the quick gate's slow tests left out. It prints each step and how long the run has taken, and exits with the first failure's status. [windows.md](windows.md) says what it leaves out and why.

It also leaves out the few tests that need the visible desktop, its keyboard, mouse, and focus to themselves, such as those that move the pointer or take the focus, so it can run beside other work or on a desktop of its own. After you change Lota's input, window, or focus code, run those tests too, in a session on the visible desktop, with nobody at the keyboard or mouse:

```sh
bash .github/windows_checks.sh --desktop
```

To ask whether your commits can change what Lota does on Windows, run `bundle exec rake windows:affected`, or `bundle exec rake "windows:affected[OLD..NEW]"` for other commits than the unpushed ones. It exits 0 and says why when they change the native code under `ext/`, a file that pins the dependencies (`Gemfile`, `Gemfile.lock`, `lota.gemspec`, `mise.toml`), or anything of Windows' own (`tasks/windows*`, `.github/windows*`, `test/native/windows*`), or when a path they change or a line they add or remove names Windows, MinGW, Win32, or a DLL outside prose: names in `doc/`, Markdown and RDoc files, the changelog, and the license texts count for nothing. It exits 1 when they do none of these. That is a guess from the diff, not a proof: plain Ruby that touches paths, processes, or the filesystem can still behave differently on Windows, and CI's Windows jobs are what check it.

### Each new test must fail first: `rake red_before_green`

A test you never saw fail proves nothing. `bundle exec rake red_before_green` runs each test your unpushed commits add or change against each commit's parent's `lib/`, `ext/`, `exe/`, `tasks/`, `bin/`, and `ipad/`. It prints each test as `red`, with the first line of its failure, or as `NEVER RED`, which fails the task. Pass a range as `git rev-list` takes it to check other commits.

It works in your checkout, which must be clean in those folders and in `test/`, and it puts them back afterward. It skips a commit whose parent's engine differs from `HEAD`'s, since rebuilding LÖVE's engine is slow. It checks the tests `rake test` runs and the parity harness's own unit tests, which `PARITY_UNITS` in `tasks/test_suites.rb` names. It skips the parity games and `test/sanitizers`, which need the reference `love` or the sanitized build, and marks `unchecked` any test that stops because the reference `love` is not built.

`rake red_before_green:unit` does the same for the unit tests alone, and builds nothing, since they load no native code: it checks a commit whatever its parent's engine, and marks `unchecked` every other test, which CI checks with `rake red_before_green` after the push, in a workflow of its own, **New tests failed first**. Nothing reverts a commit for it ([ci.md](ci.md)). The pre-push hook runs `red_before_green:unit`. Both check every commit's trailers.

A commit that changes no behavior, such as a refactor or tests of behavior already there, waives the check with a trailer that says why:

```
Red-before-green: none (refactor)
```

### The pre-push hook

`bin/setup` installs a hook that runs `rake push_check` (above) over exactly the commits you push, before git sends anything. It runs it here, in the clone you push from, and the same on every system, so a push is checked alike wherever it is made. It prints each check and how long it took, and refuses the push if one fails (`.githooks/pre-push` and `tasks/prepush.rb`).

The checks read your working tree, so the hook refuses the push unless the tree holds exactly the commit you push, before the checks run and after: that commit checked out, with no edit and no file git neither tracks nor ignores. Over HTTPS, git reads the name you push, such as `HEAD` or a branch, again once the hook ends, so a commit you make while the checks run would otherwise go out unchecked. The hook also refuses the push when that name has moved to another commit, as a branch that another worktree has checked out can while `HEAD` stays. When the hook refuses such a push, push again, and it checks the newer commit.

The hook runs nothing else, and nothing else has to pass before you push: CI runs the quick gate and the Windows checks after it. A new branch is checked from `origin/trunk`, or from `origin/HEAD` in a clone that has no `origin/trunk`.

Pushing a tag or deleting a ref runs nothing. git hands the hook the refs it pushes on standard input, and a hook that runs Lota's, such as a global one in `core.hooksPath`, can read them first. So when the hook gets no refs while `HEAD` has commits the remote lacks, it refuses the push rather than check nothing. A hook that runs Lota's in another checkout of the commit has to check after it that the name you push hasn't moved in your clone, since Lota's checks see only the checkout they run in. A push by hash, such as `git push origin "$(git rev-parse HEAD):trunk"`, sends the commit you give whatever happens meanwhile. In an emergency, such as pushing a revert to a red trunk, `LOTA_PREPUSH=skip git push` skips the checks.

The hook sets up what its checks need, so it also runs in a checkout `bin/setup` never touched, under a home where nothing is installed, as on a fresh CI runner, with only [mise](https://mise.jdx.dev) on the `PATH`. It runs under `mise x`, which installs the tools `mise.toml` pins that are missing, so the first push from a new home waits for those downloads. It trusts the checkout's `mise.toml` as `mise x` does by itself: on a CI runner (`CI=true`) without recording it, elsewhere as if you had run `mise trust`, and in mise's paranoid mode not at all, so you run `mise trust` there first. On Linux, it unpacks copies of the Ubuntu packages the computer lacks ([above](#ubuntus-packages-on-linux)). It fetches the submodules the engine builds from when they are missing, and installs the bundle in the checkout's own `vendor/bundle` when it is missing.

The hook lives in the clone's shared hooks folder as a stub that runs `.githooks/pre-push` from whichever worktree pushes, so every worktree has it. `bin/setup` leaves alone a `pre-push` it did not write, and says so.

### Switching a check off

Fix the code where you can. Where a check has to be off at one place, such as with a `# rubocop:disable` comment, add an alibi for that place with [Alibi](https://github.com/setdef/Alibi). Until you do, `rake lint:alibi` fails, before your push and in the gates:

```console
$ mise x -- alibi add .config/alibi/rubocop-directives-never.kdl lib/lota/example.rb:12
```

`alibi add` asks what you tried, what shows the check has to be off there, why no change to the code satisfies it, and the reason. Each file in `.config/alibi/` says what it bans and why. Commit it with the code. Only Alibi writes these files. When the code an alibi quotes changes, the check fails until you remove the alibi and, if the check is still off there, add it again.

When you add a folder at the top of Lota, a test fails until each glob there that lists Lota's folders has it. Don't write `**/` in place of the list: Alibi reads the files on disk, whatever git knows of them, so `**/` also reaches what else your checkout has in it, such as another worktree. No command changes a glob. Move the file away, write it again with `alibi init`, and add its alibis again.

Alibi has no build for Windows on ARM64 or for macOS on Intel, its Linux build needs glibc 2.28, or 2.39 on ARM64, and its macOS build needs macOS 26. There `rake lint:alibi` says so and checks nothing, and CI checks your push.

### Where doc comments go

A public declaration's doc comment is on its signature in `sig/` ([documentation_style.md](documentation_style.md)). [Conveyance](https://github.com/setdef/Conveyance) fails one that is in `lib/`, and `rake lint:conveyance` runs it, before your push and in the gates. This moves such a comment onto its declaration:

```console
$ mise x -- conveyance move
```

It moves no comment while one has nowhere to go, and says what to do about that one. A `:call-seq:` on its own stays in `lib/`, so take it out of a comment before the move, and put it back above the method afterwards. `rake rdoc:coverage` is the other half: it fails a public declaration in `sig/` that has no doc comment.

Conveyance has no build for Windows or Linux on ARM64 or for macOS on Intel, and its macOS build needs macOS 26. There `rake lint:conveyance` says so and checks nothing, and CI checks your push.

### How files relate

Some rules hold between files, such as that each workflow calls the release of [Cutter](https://github.com/setdef/Cutter) that `mise.toml` pins. [CrossLint](https://github.com/setdef/CrossLint) checks those it can state as data, in `.config/crosslint/`, and `rake lint:crosslint` fails a file that breaks one, before your push and in the gates:

```console
$ mise x -- crosslint check
.github/workflows/build-cop.yml:1: build-cop: no pin in mise.toml (lota/cutter-of-one-release)
crosslint: checked 2 workflow-calling-cutter and 1 pause-report artifacts: 1 error
```

Each rule's comment in `.config/crosslint/lota/plugin.kdl` says why it holds. A warning fails the check too, since CrossLint only warns when a rule finds no file to check. Rules that need Lota loaded stay in Ruby: `rake rbs:parity` compares `sig/` with what Ruby itself says `lib/` and the extension define, and tests under `test/` hold the rest.

CrossLint has no build for Windows or Linux on ARM64 or for macOS on Intel, its Linux build needs glibc 2.28, and its macOS build needs macOS 26. There `rake lint:crosslint` says so and checks nothing, and CI checks your push. So does `rake lint:cutter` on Windows on ARM64, on Linux on ARM64 with a glibc before 2.39, on macOS on Intel, and on macOS before 26.

### Other tasks

`bundle exec rake -T` lists them all. These are the ones you meet most:

- `rake compile` builds the engine and the extensions and copies `Lota::Native` into `lib/lota`. CMake decides what to rebuild, so a build with no changes takes a second or two. Where ccache is on the `PATH`, CMake compiles through it, so a new checkout reuses what another on this computer compiled. On Linux, `tmp/` records the compilers that built it, and when they change, as when a distribution moves to a newer GCC, `rake` removes `tmp/` once and builds from scratch rather than fail in CMake's `project()`. On every system it also records the Ruby, `cmake`, and `ninja` the extension's builds were configured with, and when a version manager moves or upgrades one of them, it configures those builds again where they are, which rebuilds only what the change reaches.
- `rake test` runs every test, unit and integration; `rake test:native` runs the native suite under the sanitizers, in a build of its own in `tmp/sanitize`; `rake test:parity` runs the [parity harness](parity.md).
- `rake bindings:generate` writes the generated bindings, signatures, and `lib/lota/error_message/names.rb` from LÖVE's `wrap_*.cpp` files and the rules in `ext/lota/bindings.rb`. Never edit what it writes. `rake bindings:check` fails until the committed files match, and `rake "bindings:report[tmp/report.txt]"` lists every LÖVE function that fits no rule or several. [engine.md](design/engine.md) says how the bindings hold LÖVE's objects.
- `rake engine:sources` regenerates the list of LÖVE sources the engine compiles on this platform, after a bump of `vendor/love`; `engine:sources:check` fails until you do.
- `rake ios:sdl3`, `rake android:deps`, and `rake android:sources` build for phones, as [the phone guide](../guide/phones.md) describes. The gate runs none of them.
- `rake package:native` builds the precompiled gem for this platform, and `package:check` and `package:install` check it, as [ci.md](ci.md) describes.
- `rake "package:app[pkg/lota-VERSION-PLATFORM.gem]"` builds, from that gem, the one that developers install, Lota's app with its Ruby in it, into `dist/gem` ([packaging.md](design/packaging.md), "Lota is an app"). `bash .github/app_gem.sh dist/gem/lota-VERSION-PLATFORM.gem "$(mise where github:outfit-rb/builds)"` installs it with the Ruby on your `PATH`, which has to be another than 4.1, and runs games from it, one of them in a window, and one with gems that a copy of the second argument's ruby installs.
- `rake "fuser[pkg/lota-VERSION-PLATFORM.gem]"` builds the fuser app for this platform into `dist/fuser`, or into the folder a second argument names: the app that makes a `.lota` dropped on it, or given to its program, into an app of its own ([packaging.md](design/packaging.md), "A game in one file"). It needs the network, and its app has the gem it is given, the Fledge that it was built with, and what that Fledge would download. The fuser's program given `--build GAME.lota` makes the app beside the `.lota` without opening a window, which is how its window does it.
- `rake cpp` runs clang-format and clang-tidy over Lota's C++, and `rake cpp:format:fix` fixes the layout. clang-tidy reads only the sources your system compiles, so a change to Objective-C++ is checked only on macOS, and the sources only Windows compiles, such as `dialogs_windows.cpp`, only by the Windows checks on x64 ([windows.md](windows.md)).
- `rake lint:workflows` checks `.github/workflows` with actionlint and shellcheck.
- `rake bench` times draw calls in Lota and in LÖVE, and FLASH-BLIP, a parity game, whole in both, under each of Ruby's JITs. `BENCH_SCENARIOS` names the scenarios to run, and `tasks/bench.rake` lists its other settings. `rake bench:ios` runs the draw-call scenarios on an iPhone or iPad connected to a Mac, in apps you build and install first. [benchmarks.md](benchmarks.md) shows what each measured, and how to build those apps.

## What CI does after you push

GitHub Actions runs the gate on trunk's newest push each time the run before it ends, on macOS and on Linux for x86_64 and arm64. It then installs each platform's gem on a fresh runner and runs Lövetest from it, builds and tests the Windows gems, builds phone apps in the iOS Simulator and an Android emulator, builds the iOS kit, and makes games into apps with the fuser on all five platforms. Each push to trunk first gets the quick gate on Linux and the Windows checks, in about 15 minutes with a warm compiler cache, and beside them `red_before_green` over the commits it brings. A red job on trunk stops all other work until it is fixed or reverted. A full run still red after its failed jobs ran again has every commit it brought in reverted by CI. [ci.md](ci.md) has the details.

## Try a checkout in a game

To try unreleased changes in a game, point the game at your checkout. Run `bundle exec rake compile` in the checkout, then name it in the game's `Gemfile`:

```ruby
# Gemfile
source "https://rubygems.org"

gem "lota", path: "../lota"
```

Run `bundle install` in the game's folder, then `bundle exec lota .` there. Bundler loads the checkout's `lib` as it is and builds nothing, so run `rake compile` in the checkout again after each pull.

## Read more

- [CONTRIBUTING.md](../../CONTRIBUTING.md) lists the project's rules.
- The [ADRs](adr/) record the decisions that shape Lota, starting with [ADR 004](adr/004.md).
- The [design documents](design/) say how Lota works: [translation.md](design/translation.md) for the naming rules, [engine.md](design/engine.md) for the engine, its patches, bindings, and threads, [game.md](design/game.md) for how a game runs, [public-surface.md](design/public-surface.md) for what a game can reach, and where signatures go, and [packaging.md](design/packaging.md) for gems and apps. Each patch in `ext/lota/engine/` says in its header what it changes and why.
- [parity.md](parity.md) covers Lövetest, the parity harness, and how tests share your desktop.
- [ci.md](ci.md) covers continuous integration, and what to do when a commit of yours was reverted.
- [windows.md](windows.md) covers how Lota builds and tests on Windows.
- [releasing.md](releasing.md) says how a release is cut.
- [upstream/](upstream/) holds the reports Lota would file with LÖVE.
