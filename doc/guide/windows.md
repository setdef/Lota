<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Making a Game on Windows

Lota needs Ruby 4.1, and until Ruby 4.1.0 is released, that Ruby is a preview. [RubyInstaller](https://rubyinstaller.org/), where most people on Windows get Ruby, publishes no Ruby 4.1 preview. [Outfit](https://github.com/outfit-rb/builds) does, so Lota's Windows gems are built and tested on Outfit's Ruby, and a game on Windows runs on it too.

This page goes from a fresh Windows computer to a game that runs, and then to an app you can share.

## Get Lota's Ruby

Use the very Ruby Lota's gem was built on. A gem with compiled code loads only in a Ruby of the same ABI, its binary interface, and each preview of Ruby 4.1 can have another. `RbConfig::CONFIG["ruby_version"]` tells them apart, such as `4.1.0+8`.

Lota's repository names that Ruby in `.github/windows_ruby.env`: for each architecture, the archive's URL, its SHA-256, and the `ruby_version` it reports. Read the file at the tag of the Lota release you install, as `https://github.com/setdef/Lota/blob/vVERSION/.github/windows_ruby.env`, with `VERSION` the release's number. Read it again when you move to a newer Lota. Take the `x64_` lines on x64 Windows and the `arm64_` lines on ARM64.

### With mise

If your game pins its tools with [mise](https://mise.jdx.dev), have mise install the Ruby from Outfit's releases. Put this in the game's `mise.toml`:

```toml
# mise.toml
[tools."github:outfit-rb/builds"]
version = "RELEASE"
matching_regex = 'windows\.tar\.gz$'
os = ["windows"]
```

In place of `RELEASE`, put the release's number from the URL in `windows_ruby.env`, without its `v`, such as `0.3.2`. If `mise.toml` also has a `ruby` line, for macOS and Linux, limit it to those with `os = ["linux", "macos"]`. Then run:

```powershell
mise install
mise exec -- ruby -e 'puts RbConfig::CONFIG[%(ruby_version)]'
```

The last command prints the `ruby_version` that `windows_ruby.env` names. The commands on the rest of this page use this Ruby, so run them with mise activated in your shell, or each after `mise exec --`.

### By hand

Download the archive from its URL, and check that its SHA-256 is the one `windows_ruby.env` names:

```powershell
Get-FileHash ruby-4.1.0-preview2.x86_64_windows.tar.gz -Algorithm SHA256   # arm64_windows on ARM64
```

Unpack it into a folder of your own, such as `C:\Ruby41`:

```powershell
mkdir C:\Ruby41
tar -xzf ruby-4.1.0-preview2.x86_64_windows.tar.gz -C C:\Ruby41 --strip-components=1
```

Then put `C:\Ruby41\bin` first on your `PATH`, in Windows' settings for your account's environment variables, and open a new terminal.

## Install Lota and run a game

Install Lota's gem for Windows as [the README](../../README.md#installation) says: download `lota-VERSION-x64-mingw-ucrt.gem` (or `lota-VERSION-aarch64-mingw-ucrt.gem` on ARM64) and `SHA256SUMS` from the release, check the gem's SHA-256 against the file, and install it:

```powershell
gem install --local lota-VERSION-x64-mingw-ucrt.gem
lota --version
lota path\to\game
```

A game with no `Gemfile` runs now, and so does one whose gems are all pure Ruby or precompiled.

## Gems that compile

A gem with a C extension often has a precompiled build for each platform, so that installing it compiles nothing. Each precompiled build lists the versions of Ruby it is for, and some stop at Ruby 4.0. On Ruby 4.1, Bundler skips such a build and locks the gem's source build, which compiles when you install it. RubyGems.org lists each build of a gem, under its version, with the Ruby versions it takes.

So on Ruby 4.1, on every platform, more of a game's gems compile than on Ruby 4.0. On 2026-11-19, ffi 1.17.4, which `listen` needs through `rb-inotify`, and prism 2.1.0, which `rbs`, `steep`, and RuboCop need, were two: each of their precompiled builds takes Ruby older than 4.1, and `bundle lock` on Windows locked `ffi (1.17.4)` and `prism (2.1.0)`, with no platform in their names.

To compile them, install a compiler from [MSYS2](https://www.msys2.org/):

1. Install MSYS2 with the installer from msys2.org, in its default folder, `C:\msys64`.
2. In its **UCRT64** terminal, or on ARM64 its **CLANGARM64** terminal, install the compiler and `make`:

   ```sh
   pacman -S --needed mingw-w64-ucrt-x86_64-gcc make            # x64, in UCRT64
   pacman -S --needed mingw-w64-clang-aarch64-clang make        # ARM64, in CLANGARM64
   ```

3. In PowerShell, put both on your `PATH`, after Ruby, before you install a gem. On ARM64, write `clangarm64` for `ucrt64`:

   ```powershell
   $env:PATH = "$env:PATH;C:\msys64\ucrt64\bin;C:\msys64\usr\bin"
   ```

Then lock the platform you work on, as the README says for Lota's own gem, and install:

```powershell
bundle lock --add-platform x64-mingw-ucrt
bundle install
```

Both the compiler and the platform matter even for gems your game uses only to develop or test.

If your game keeps its gems in `vendor/cache` and installs with `bundle install --local`, keep there the gem file the lockfile names. For a gem the lockfile locks without a platform, that is the source gem, such as `ffi-1.17.4.gem`, not `ffi-1.17.4-x64-mingw-ucrt.gem`; `bundle install --local` stops when the file the lockfile names is missing.

## Share the game

`lota fuse` builds a Windows app on Windows, into a `.zip` and a `-setup.exe` that a player runs without Ruby. It needs [Git for Windows](https://git-scm.com/download/win), and the compiler [above](#gems-that-compile) for any gem the app ships whose C extension compiles. [Sharing a game](sharing.md) has the rest: what it needs, its options, signing a Windows app, and how it ships your gems.

The app opens no console. Ruby has no YJIT on Windows, so a Windows app runs without it ([Sharing a game](sharing.md#restarting-and-what-is-missing)).
