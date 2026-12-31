<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Making a Game on Windows

This guide sets up a Windows 11 computer, on x64 or ARM64, to make games with Lota. If your game doesn't use gems, you need only its first section. [How Lota runs and ships a game](how-apps-work.md) explains why a game with gems needs a second Ruby.

## Install Lota and run a game

If you have no Ruby, install one with [RubyInstaller](https://rubyinstaller.org/downloads/). Any Ruby from 3.1 on will do, and Lota needs neither RubyInstaller's Devkit nor MSYS2.

In PowerShell, install Lota, and run a game:

```powershell
gem install lota
lota --version
lota path\to\game
```

A game with no `Gemfile` runs now. If you don't have a game yet, [make your first](first-game.md).

### Install from a GitHub release

To install a file that you download yourself, take `SHA256SUMS` and the gem for your computer from a [GitHub release](https://github.com/setdef/Lota/releases): `lota-VERSION-x64-mingw-ucrt.gem`, or `lota-VERSION-aarch64-mingw-ucrt.gem` on ARM64 with a Ruby for ARM64. In PowerShell, check that the gem's SHA-256 is the one that `SHA256SUMS` lists for it:

```powershell
Get-FileHash lota-VERSION-x64-mingw-ucrt.gem -Algorithm SHA256
```

Then install it:

```powershell
gem install --local lota-VERSION-x64-mingw-ucrt.gem
```

## Install a game's gems

A game that has a `Gemfile` needs its gems, and you install those with a copy of the Ruby in Lota: Ruby 4.1.0 from release 1.4.0 of [outfit-rb/builds](https://github.com/outfit-rb/builds). Lota never uses the gems of another build of Ruby. Install it by [Outfit's guide](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/install-with-mise.md), with `version = "1.4.0"` where the guide has `"latest"`. When `ruby -v` prints `ruby 4.1.0` in the game's folder, run:

```powershell
bundle install
lota .
```

If PowerShell no longer finds `lota` there, run `gem install lota` again, with this Ruby. [The README](../../README.md#gems-tests-and-irb) shows what else this Ruby is for, such as a game's tests.

## Gems that compile

A gem with a C extension often has a precompiled build for each platform, so that installing it compiles nothing. Each precompiled build lists the versions of Ruby it is for, and some stop at Ruby 4.0. Lota's Ruby is 4.1, for which Bundler skips such a build and locks the gem's source build, which compiles when you install it. RubyGems.org lists each build of a gem, under its version, with the Ruby versions it takes.

So more of a game's gems compile on Ruby 4.1 than on Ruby 4.0. ffi 1.17.4, which `listen` needs, and prism 2.1.0, which RuboCop needs, are two. In `Gemfile.lock`, such a gem has no platform after its version.

To compile them, install a compiler from [MSYS2](https://www.msys2.org/):

1. Install MSYS2 with the installer from msys2.org, in its default folder, `C:\msys64`.
2. In its **UCRT64** terminal, or on ARM64 its **CLANGARM64** terminal, install the compiler and `make`:

   ```sh
   pacman -S --needed mingw-w64-ucrt-x86_64-gcc make            # x64, in UCRT64
   pacman -S --needed mingw-w64-clang-aarch64-clang make        # ARM64, in CLANGARM64
   ```

3. In PowerShell, put both on your `PATH`, at its end, before you install a gem. On ARM64, write `clangarm64` for `ucrt64`:

   ```powershell
   $env:PATH = "$env:PATH;C:\msys64\ucrt64\bin;C:\msys64\usr\bin"
   ```

Then lock the platform you work on, and install:

```powershell
bundle lock --add-platform x64-mingw-ucrt
bundle install
```

Both the compiler and the platform matter even for gems your game uses only to develop or test.

If your game keeps its gems in `vendor/cache` and installs with `bundle install --local`, keep there the gem file the lockfile names. For a gem the lockfile locks without a platform, that is the source gem, such as `ffi-1.17.4.gem`, not `ffi-1.17.4-x64-mingw-ucrt.gem`; `bundle install --local` stops when the file the lockfile names is missing.

## Share the game

The Lota Fuser makes a Windows app of your game, with a setup program that players expect. [Sharing a game](sharing.md) shows how. If your game has a gem that compiles, the fuser needs the compiler from [Gems that compile](#gems-that-compile) too.

The fuser finds MSYS2 wherever its installer put it, and you don't have to set `PATH` for it. If you unpacked or moved MSYS2 yourself, or have more than one, set the environment variable `MSYS2_PATH` to its folder, such as `D:\msys64`, and start the fuser again.

An app on Windows doesn't open a console, so what your game prints goes nowhere. To see it, start the app from Git Bash, and send its output to a file:

```sh
"Sample Game-x64-mingw-ucrt/Sample Game.exe" > output.txt 2>&1
```
