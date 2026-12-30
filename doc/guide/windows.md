<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Making a Game on Windows

Lota is a gem with a Ruby in it, the one that the apps you make with Lota run on, so a game runs on one Ruby from your first `lota` to your player's computer. You need another Ruby to install the gem, and, if your game uses gems, a copy of Lota's to install those.

This page goes from a fresh Windows 11 computer to a game that runs, and then to an app you can share.

## Install Lota and run a game

If you have no Ruby, install one with [RubyInstaller](https://rubyinstaller.org/downloads/). Any Ruby from 3.0 on will do, and Lota needs neither RubyInstaller's Devkit nor MSYS2.

From Lota's [latest release](https://github.com/setdef/Lota/releases/latest), download `SHA256SUMS` and the gem for your computer: `lota-VERSION-x64-mingw-ucrt.gem`, or `lota-VERSION-aarch64-mingw-ucrt.gem` on ARM64 with a Ruby for ARM64. In PowerShell, check that the gem's SHA-256 is the one that `SHA256SUMS` lists for it:

```powershell
Get-FileHash lota-VERSION-x64-mingw-ucrt.gem -Algorithm SHA256
```

Then install the gem, and run a game:

```powershell
gem install --local lota-VERSION-x64-mingw-ucrt.gem
lota --version
lota path\to\game
```

A game with no `Gemfile` runs now. One that has a `Gemfile` needs its gems first, and you install those with a copy of the Ruby in Lota: Ruby 4.1.0 from release 1.3.0 of [outfit-rb/builds](https://github.com/outfit-rb/builds). Lota never uses the gems of another build of Ruby. Install it by [Outfit's guide](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/install-with-mise.md), with `version = "1.3.0"` where the guide has `"latest"`. When `ruby -v` prints `ruby 4.1.0` in the game's folder, run:

```powershell
bundle install
lota .
```

If PowerShell no longer finds `lota` there, install Lota's gem again, with this Ruby. [The README](../../README.md#gems-tests-and-irb) shows what else this Ruby is for, such as a game's tests.

## Gems that compile

A gem with a C extension often has a precompiled build for each platform, so that installing it compiles nothing. Each precompiled build lists the versions of Ruby it is for, and some stop at Ruby 4.0. Lota's Ruby is 4.1, for which Bundler skips such a build and locks the gem's source build, which compiles when you install it. RubyGems.org lists each build of a gem, under its version, with the Ruby versions it takes.

So on Ruby 4.1, on every platform, more of a game's gems compile than on Ruby 4.0. On 2026-11-19, ffi 1.17.4, which `listen` needs through `rb-inotify`, and prism 2.1.0, which `rbs`, `steep`, and RuboCop need, were two: each of their precompiled builds takes Ruby older than 4.1, and `bundle lock` on Windows locked `ffi (1.17.4)` and `prism (2.1.0)`, with no platform in their names.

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

`lota fuse` builds a Windows app on Windows, into a `.zip` and a `-setup.exe` that a player runs without Ruby. For a game with a gem that has to compile, it needs the compiler from [Gems that compile](#gems-that-compile). [Sharing a game](sharing.md) has the rest: what it needs, its options, signing a Windows app, and how it ships your gems.

The app opens no console, and turns YJIT on.
