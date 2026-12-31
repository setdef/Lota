<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Building and Testing on Windows

Lota ships gems for Windows on x64 and ARM64, for [Outfit](https://github.com/outfit-rb/builds)'s Ruby. That Ruby is built with MinGW, and a native extension has to match it, so Lota builds LÖVE's engine and its libraries with MinGW too, where LÖVE's own Windows build uses Microsoft's compiler ([packaging.md](design/packaging.md), "Windows builds with MinGW"). This page says how CI builds and tests those gems, and what its tests cannot reach.

Lota's Windows Ruby is the one Fledge's Windows runtime is made from: Outfit's, from the release of outfit-rb/builds that Fledge's `runtime/sources.yml` names. So CI, a push from your own computer, and a fused app all run the same Ruby, which mise installs from `mise.toml`'s pin on Windows as it does elsewhere ([development.md](development.md), "Moving Ruby's pin").

This Ruby has every DLL its extensions load, so it runs with no MSYS2 on the computer. It isn't RubyInstaller's, so it has no `RubyInstaller::Runtime` and finds no compiler by itself: a gem compiles only where MSYS2's toolchain is on the `PATH`. Its command for RubyGems is `gem.cmd` alone, with no script named `gem`, so Lota's tools run RubyGems as `ruby tasks/gem_command.rb`.

## Windows has checks of its own, outside the gate

The gate, `bundle exec rake`, has only ever run on macOS and Linux. Of the tasks that build or test the native code, `rake compile` and `rake test:at_once` work on Windows, and nobody knows which others do. Windows has a workflow of its own instead, `.github/workflows/windows.yml`, which builds and tests without the gate's Rake tasks and without Bundler; `ci.yml` calls it for both platforms, and the quick gate on trunk (`quick-gate.yml`) for x64. The workflow's steps are the recipe for a Windows build by hand, and `.github/windows_checks.rb` runs its checks, each a class in `tasks/windows_checks/`. The classes' tests run on every system, since a stand-in answers there for the compiler, `lota`, or Windows. So they show what a check makes of an answer, and only a run on Windows shows what Windows answers.

Bundler and the checks that build nothing do run there. On 2026-11-15, on x64, `bundle install` installed the whole bundle, compiling the gems that need it, in about 80 seconds from nothing, and `rake test:unit`, RuboCop, Steep, and `rake reuse:lint` ran there, and pass once the unit tests' paths and RuboCop's line endings were made the same on every system. On 2026-12-23, `rake compile` built the engine and the extensions there in 720 seconds from nothing, on a busy computer with 32 threads. So the pre-push hook, `rake push_check`, builds and tests on Windows as it does elsewhere ([development.md](development.md)). `Gemfile.lock` lists `x64-mingw-ucrt` for it; ARM64 Windows has not been tried. The gate's other tasks, and with them the sanitizers and `rake red_before_green` over tests that need the native extension, still never run there. clang-tidy does, but over the C++ only Windows compiles alone, in the build job below.

## The Windows build job

The **Windows build** job runs once for x64 and once for ARM64:

1. It builds LÖVE's libraries from source at the versions LÖVE builds against (`tasks/windows_build.rb`), with GCC from MSYS2's UCRT64 environment on x64 and clang from its CLANGARM64 environment on ARM64, the kind of toolchain each Ruby is built with. Every library but SDL and OpenAL Soft links statically, so the extension needs no DLL but `SDL3.dll`, `OpenAL32.dll`, and Windows' own. SDL is a DLL, as LÖVE's own Windows build ships it, so the extension and the test-only extension share one SDL, as they do on macOS and Linux. SDL draws with OpenGL on both; LÖVE's own ARM64 build ships ANGLE's OpenGL ES instead, which Lota does not.
2. It checks `ext/lota/engine/sources_windows.cmake` against `vendor/love`, configures through `ext/lota/extconf.rb` with the test-only extension, and builds the engine and both extensions.
3. It checks that Lota's own code still treats warnings as errors; on x64, that clang-tidy finds nothing in the C++ only Windows compiles, such as `preload_windows.cpp`, which the gate's clang-tidy on macOS and Linux cannot read (`windows_checks.rb tidy`, with the clang-tidy `mise.toml` pins, whose wheel is built for x64 alone); and that the extension's DLLs are the expected ones and load from the gem's own folder, even with a decoy of each of them first on the `PATH`.
4. It restarts a game, and opens a window with Windows' own OpenGL, which passes when SDL makes a context. Windows' own OpenGL is version 1.1 and the engine refuses it, so this checks only that the window opens.
5. It builds the gem (`ruby .github/windows_checks.rb package`). The binding generator's tests need clang-format, which the job installs at `mise.toml`'s version.
6. It runs Lota's tests on Mesa's software OpenGL, llvmpipe, as LÖVE's own Windows CI runs Lövetest. On x64 Mesa comes from mesa-dist-win's release 24.2.4, as LÖVE's does. On ARM64, which mesa-dist-win does not build for, it comes from MSYS2, with llvmpipe's linear rasterizer off (`LP_PERF=no_rast_linear`), which from Mesa 25 reads the wrong elements of a uniform array or matrix. Mesa goes beside Ruby's program, where Windows finds it before System32's.

`ruby .github/windows_checks.rb tests` runs each file of `rake test`'s suite in a Ruby of its own, keeps each one's output as the artifact `windows-tests-PLATFORM`, and lists every skip with its reason in the run's summary. It then fails if the tests miss code that they have to run ([development.md](development.md#what-no-test-runs-rake-coverage)).

## What the tests skip on Windows

- `tasks/windows_excluded.rb` names each file and test that doesn't run, with its reason. Most are in `test/tasks`, and need a program the tests' `PATH` lacks, such as `patch`, `make`, or the whole bundle, or test what only macOS or Linux does. The unit tests in those files run all the same. A test you add runs on Windows unless you list it there.
- A test that reads `/dev/fd`, deletes a file another handle holds open, or runs `lota` under the bundle skips.
- On the ARM64 runner a window of the shell's holds the foreground, so Windows gives no test window keyboard focus. CI sets `LOTA_FOREGROUND_HELD=1` there, and Lövetest's `setGrabbed` test skips (`test/lovetest/held_foreground.rb`). LÖVE's own CI runs no Lövetest on Windows ARM64.

## The Windows delivery job

Back in `ci.yml`, the **Windows delivery** job installs the gem the build job built, on a runner that built nothing, and runs from it the games the macOS and Linux delivery jobs run, Lövetest among them ([ci.md](ci.md), "The gem's checks"). `fuse.yml` then builds the fuser from the gem, makes games into apps with it, and runs the apps.

A runner has no GPU, so the job puts Mesa's OpenGL beside Ruby's program. It takes the DLLs from the build job, which keeps them as the artifact `mesa-PLATFORM`, so Lövetest draws with the Mesa the build job's tests drew with, and the runner sets up without MSYS2. The delivery check lets a module load from Ruby's folder, so it can't tell a DLL of Lota's that Mesa also carries from one the gem holds. The build job's closure check, which runs where there is no Mesa, is what fails a gem that needs a DLL it lacks.

## The Windows checks, on a Windows computer of your own

If you have a Windows computer, you can run Lota's Windows checks there while you work on what Lota does on Windows, rather than find out from CI. Install [mise](https://mise.jdx.dev), then run `bin/setup.ps1` from PowerShell in the checkout. It installs what the checks need from Lota's own pins, and running it again changes nothing:

- Ruby, Python, the REUSE tool, clang-format, which the pre-push hook runs, and on x64 clang-tidy, actionlint, ShellCheck, [Cutter](https://github.com/setdef/Cutter)'s command line, [Alibi](https://github.com/setdef/Alibi), [CrossLint](https://github.com/setdef/CrossLint), and [Conveyance](https://github.com/setdef/Conveyance), through mise, at `mise.toml`'s versions. `mise.toml` limits every other tool to Linux and macOS with mise's `os` option.
- The packages `windows.yml` installs, in the MSYS2 at `C:\msys64` or in a RubyInstaller devkit's: `patch`, `make`, and UCRT64's GCC, CMake, Ninja, and ccache. When there is neither, it asks, then installs MSYS2 with winget, which may need administrator rights.
- LÖVE's source, the `vendor/love` submodule.

It installs no bundle: the checks below run without Bundler, and the pre-push hook installs the bundle the first time it runs. Some of the bundle's gems compile, and each push builds what changed, so push from a UCRT64 shell, whose `PATH` has the compiler. The script below runs itself again under `mise x`, so it finds the REUSE tool and the other tools without a `PATH` of your own, and `windows_checks.rb package` takes the same from `mise env`. From the checkout's root, in a UCRT64 shell on the computer's desktop, where windows open and the GPU draws, run:

```sh
bash .github/windows_checks.sh
```

The script runs the Ruby `mise.toml` pins. It takes `windows.yml`'s steps for x64, in their order, and installs the gems the tests need where they are missing. It leaves out the gem, which the quick gate leaves to the gate, and Mesa, since the computer has a GPU, and runs the tests with the quick gate's slow tests left out (`windows_checks.rb tests --quick`). It builds through ccache, as CI does. It takes minutes, so the pre-push hook never runs it, and CI runs the same steps after every push ([development.md](development.md)).

### The tests that need the desktop to themselves

A few tests need the visible desktop, its keyboard, mouse, and focus to themselves. They move Windows' pointer and read it back, confine it to their window, take the keyboard focus or bring a window to the front, write the clipboard, or ask which window is in front. Another program on the same desktop doing any of that between their two steps fails them, and they do the same to it. The desktop input lock keeps Lota's own tests from doing it to each other, but not other projects' programs. On a desktop that is not on the screen, such as one a service gives each run of its own, Windows refuses those calls outright, though windows still open, take focus, change size and state, and draw there. `tasks/windows_desktop.rb` names those tests and says why each one needs the desktop.

So the script leaves them out (`windows_checks.rb tests --shared`), and its run can share a desktop with other work or have one of its own. To run only them, after building as before, use:

```sh
bash .github/windows_checks.sh --desktop
```

Run it after you change Lota's input, window, or focus code, or the tests of them. Run it in a session on the visible desktop, with nobody using the keyboard or mouse and no other program's tests running. CI runs both sets, since a runner's desktop belongs to its job alone.

## What CI cannot check

GitHub's Windows runners have no GPU and no audio device. CI therefore draws only on llvmpipe, takes no input from a person, and plays sound to no real device. Outside CI, a game built this way has been played on a Windows PC, with its window, input, and sound. On an NVIDIA RTX 4090, Lövetest gave the same results in Lota's x64 build as in LÖVE's own build of the same commit, on Vulkan and on OpenGL: the same passes, the same 13 skips, and LÖVE's `setGrabbed` test failing only where its window lacked keyboard focus. At a 300% display scale both reported the same window size and DPI scale. The ARM64 build has run only on CI.

The parity harness has not been ported to Windows, since it injects its test libraries with `LD_PRELOAD` or `DYLD_INSERT_LIBRARIES`. So a difference seen on Windows is checked by hand against LÖVE's own build of the same commit, as that comparison was on 2026-11-09.
