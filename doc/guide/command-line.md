<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# The Command Line

Three programs take arguments: `lota`, which runs a game while you make it; the fuser's program, which makes a game into an app; and the program of an app that the fuser made. This page lists what each takes. [Files and folders](files.md) lists what they read and write.

## `lota`

```text
lota --version
lota --help
lota GAME [OPTIONS] [ARGUMENTS]
lota
```

`GAME` is one of these:

| `GAME` | What Lota runs |
| --- | --- |
| A folder | The `main.rb` in it, after its `conf.rb`, if it has one. If it has a `Gemfile`, the game has the gems of its `Gemfile.lock`, in every group. |
| A file that ends in `.rb` | That file in place of `main.rb`, with the `conf.rb` beside it. Lota doesn't read a `Gemfile`. |
| A `.lota` | The game in it. Lota doesn't read a `Gemfile`. |

With no `GAME`, `lota` prints its usage and opens a window. Drop a `.lota` or a game's folder on the window to play it. `--version` and `--help` count only as the first argument.

The options are LÖVE's, and may come before or after `GAME`:

| Option | What it does |
| --- | --- |
| `--fused` | Runs the game as an app would: `Lota::Filesystem.fused?` is `true`, and the game saves [where an app saves](files.md#where-a-game-saves). |
| `--renderers LIST` | Draws with one of the renderers in `LIST`, with commas between them: `metal`, `vulkan`, `opengl`. |
| `--excluderenderers LIST` | Draws with none of the renderers in `LIST`. |
| `--game PATH` | Runs the game at `PATH`, as `GAME` does. |
| `--console` | Does nothing. In LÖVE, it opens a console on Windows. |
| `--` | Ends the options. Every argument after it is the game's. |

Lota hands every other argument to the game, in order, as the first argument of `Lota.load`:

```sh
lota sample_game --level 2   # Lota.load(["--level", "2"])
```

`lota` exits with the status that the game gives `Lota::Event.quit`, or with 0. It exits with 1 when the game ended on the error screen, and when the game couldn't start.

`lota` runs every game with YJIT on, on the Ruby inside Lota, whichever Ruby installed it.

## The fuser's program

The fuser's program opens [its window](sharing.md#make-the-app). With `--build` as its first argument, it makes one app, with no window and no desktop, and exits:

```text
Lota Fuser --build GAME.lota [FOLDER] [OPTIONS]
```

| System | The program |
| --- | --- |
| macOS | `Lota Fuser.app/Contents/MacOS/Lota Fuser` |
| Windows | `Lota Fuser.exe` |
| Linux | `Lota Fuser`, in the folder that you unpacked |

It writes the app into `FOLDER`, or beside `GAME.lota` if you leave that out.

| Option | What it gives the app |
| --- | --- |
| `--identifier ID` | The name by which the system knows the app, in letters, digits, hyphens, and periods, such as `com.example.SampleGame`. Without it, `com.example.` and the game's identity. |
| `--app-version VERSION` | Its version. Without it, `0.0.0`. A game's `t.version` is the version of LÖVE that it was written for, and is never the app's. |
| `--icon PATH` | Its [icon](files.md#icons), from the files at `PATH` in the game. Without it, the system's default icon. |
| `--sign IDENTITY` | A signature: on macOS, with an identity in your keychain; on Windows, with the certificate that has this thumbprint. |
| `--sign-command COMMAND` | On Windows, a signature from a command of yours. The fuser runs it for each program and library, the uninstaller, and the setup program, with the file's path in place of `%1`. |
| `--notarize PROFILE` | On macOS, Apple's notarization of the app that `--sign` signed with a Developer ID Application identity, with the credentials that `xcrun notarytool store-credentials PROFILE` keeps. It waits for Apple. |

The app gets the gems outside every group of the game's `Gemfile`, and those of the groups that Bundler's setting `with` names, from the variable `BUNDLE_WITH` or from `.bundle/config` in the `.lota`. For two groups, write `BUNDLE_WITH=sound:network`.

The fuser refuses `--sign` together with `--sign-command`, `--notarize` without `--sign`, and signing on Linux. It takes `--option VALUE` and `--option=VALUE`, and doesn't take shortened options.

It prints the path of each file that it wrote on standard output, one on a line, and everything else on standard error. It exits with 0 when it made the app, and with 1 when it didn't:

```console
$ "Lota Fuser-x86_64-linux/Lota Fuser" --build "Sample Game.lota" dist --app-version 1.0.0
/home/you/dist/Sample Game-x86_64-linux.tar.gz
/home/you/dist/Sample Game-x86_64-linux.deb
```

Given `--build` alone, it prints its usage and exits with 1. If the usage says "a setup program on Windows", this fuser writes the installer of every system, which that of Lota 0.9 and earlier doesn't. The fuser of Lota 0.8 ignores every option, and exits with 0.

> [!WARNING]
> PowerShell doesn't wait for a program that has a window, and the fuser is one. From a script on Windows, run it in Git Bash, or the script goes on before the app is made.

## An app's program

An app hands its program's arguments to its game, but for the options in [`lota`](#lota)'s table. `--game` is the game's too. It has one more:

| Option | What it does |
| --- | --- |
| `--lota-check` | Loads the game's `conf.rb` and `main.rb`, and then the app's gems, and exits: with 0 when everything loads, and with 1, saying what is missing, when something doesn't. It counts only as the first argument. |

The check runs without a window, a display, or a sound card, and doesn't call `Lota.load`. [Checking an app without a window](sharing.md#checking-an-app-without-a-window) shows how to use it.

What the game prints goes where its program's output goes: to the terminal that started it, a pipe, or a file. On Windows, an app doesn't open a console, so it prints nothing unless its output goes to a pipe or a file. Into either one, Ruby holds what the game prints until there's enough to write, or until the game ends, so a game that is stopped can lose its last lines. To write each line at once, put this at the top of `conf.rb`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
$stdout.sync = true
```
<!-- SPDX-SnippetEnd -->
