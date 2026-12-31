<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Sharing a Game

This guide takes a game that runs on your computer to an app that someone installs, with no terminal. The person who plays it needs neither Ruby nor Lota.

The Lota Fuser does the work. It's an app that takes a game in one file, a `.lota`, and makes an app for the system that you run it on. For the other systems, run it on a computer that has them, or [have a CI service do it](#making-apps-in-ci). For phones, see [Building a game for iPhone, iPad, and Android](phones.md).

If you haven't made a game yet, [Your first game](first-game.md) goes from nothing to an app.

## Get the fuser

Download it from [Lota's latest release](https://github.com/setdef/Lota/releases/latest), and install or unpack it:

| Your computer | The file |
| --- | --- |
| A Mac with Apple silicon | [`Lota.Fuser-arm64-darwin.dmg`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-arm64-darwin.dmg) |
| Windows 11 | [`Lota.Fuser-x64-mingw-ucrt-setup.exe`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-x64-mingw-ucrt-setup.exe) |
| Windows 11 on ARM64 | [`Lota.Fuser-aarch64-mingw-ucrt-setup.exe`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-aarch64-mingw-ucrt-setup.exe) |
| Linux on x86_64 | [`Lota.Fuser-x86_64-linux.tar.gz`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-x86_64-linux.tar.gz) |
| Linux on ARM64 | [`Lota.Fuser-aarch64-linux.tar.gz`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-aarch64-linux.tar.gz) |

The fuser isn't signed, so your computer may warn you when you open it. [Opening an app that isn't signed](#opening-an-app-that-isnt-signed) says how to go on.

## Name your game

The app gets its name from your game's `conf.rb`, and saves the player's files under the game's identity. Set both before you share it, and don't change the identity afterward, or your players lose their saves:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# conf.rb
def Lota.conf(t)
  t.identity = "sample_game"       # the folder that your game saves in
  t.window.title = "Sample Game"   # the app's name
end
```
<!-- SPDX-SnippetEnd -->

## Pack it in one file

A `.lota` is your game's folder as a `.zip`, with `main.rb` at its top and its name changed.

1. In your file manager, open the game's folder, and select what the game needs: `main.rb`, `conf.rb`, your other Ruby files, your images, and your sounds. Leave out what it doesn't, such as tests, notes, and the files that you draw in. Everything in the `.lota` goes into the app.
2. Compress the selected files into a `.zip`. On a Mac, Control-click them, and choose Compress. On Windows, right-click them, and choose Compress to, and then ZIP File. On Linux, right-click them, and choose Compress.
3. Change the file's name to end in `.lota`: `Sample Game.lota`.

> [!WARNING]
> Compress the files, and not the folder that they're in. Otherwise `main.rb` is one folder too deep. The fuser makes an app anyway, and the app shows an error in place of your game.

In a terminal, on a Mac or Linux, this does the same from inside the game's folder, and leaves out `test` and hidden files:

```sh
zip -r "../Sample Game.lota" . -x "test/*" ".*" "*/.*"
```

[What a `.lota` can hold](files.md#what-a-lota-can-hold) lists the names that Lota refuses, so that a game that plays on one system plays on every one.

## Make the app

Open the fuser, and drop your `.lota` on its window. The window says what it's doing, and then `Made Sample Game.lota into an app:`, with the paths of what it wrote. They're beside your `.lota`. If you drop several games, it makes them one after another.

It writes two forms of the same app:

- **An installer**, for most players: a `.dmg` on macOS, a `-setup.exe` on Windows, and a `.deb` on Linux.
- **An archive**, a `.tar.gz` or a `.zip`, for players who'd rather not install, or whose Linux doesn't take a `.deb`.

If the fuser can't make the app, it writes none, and its window says why.

> [!WARNING]
> Make apps only of games that you trust. A game's `conf.rb` and `Gemfile` are Ruby, and the fuser runs both. A gem that compiles runs code too.

## Try it as a player would

Install the app, start it, and play. Then try it on a computer that has never had Ruby on it, or have a friend try it. Look for a file that you left out of the `.lota`: the game shows [the error screen](first-game.md#read-an-error) when it asks for one that isn't there.

## Give it to your players

Upload the installer and the archive for each system wherever you share your game, such as itch.io or a GitHub release. Tell people which file is theirs:

| They have | They need |
| --- | --- |
| A Mac with Apple silicon, on macOS 26 or newer | `Sample Game-arm64-darwin.dmg` |
| Windows 11 | `Sample Game-x64-mingw-ucrt-setup.exe` |
| Windows 11 on ARM64 | `Sample Game-aarch64-mingw-ucrt-setup.exe` |
| Debian, Ubuntu, or a system based on them | `Sample Game-x86_64-linux.deb`, or `Sample Game-aarch64-linux.deb` on ARM64 |
| Another Linux | `Sample Game-x86_64-linux.tar.gz`, or `Sample Game-aarch64-linux.tar.gz` on ARM64 |

[Which systems an app runs on](files.md#which-systems-an-app-runs-on) has the details.

When you give someone an app, you give them Lota and its libraries too, and their licenses ask some things of you. [Licenses](how-apps-work.md#licenses) explains which.

### Opening an app that isn't signed

Until you sign your app, macOS and Windows warn the people who download it. Tell them what to expect:

- **On a Mac,** the first try is refused. In System Settings, they click Privacy & Security, scroll down, and click Open Anyway. [Apple's page](https://support.apple.com/en-us/102445) shows it.
- **On Windows,** when a blue window says that Windows protected their PC, they click More info, and then Run anyway.

To have no warning, sign the app with a certificate from Apple, or from a company that sells them for Windows. The fuser's program takes yours: see the next section.

## Give it a version, an icon, and an identifier

The window asks for nothing, so an app that you made by dropping a game has the version 0.0.0, no icon, and an identifier that begins with `com.example`. For a game that you release, give it better ones. The fuser's program takes them as options, in a terminal. On Linux, from the folder where you unpacked the fuser:

```sh
"Lota Fuser-x86_64-linux/Lota Fuser" --build "Sample Game.lota" \
  --identifier com.example.SampleGame --app-version 1.0.0 --icon icons/icon
```

On a Mac, the program is `/Applications/Lota Fuser.app/Contents/MacOS/Lota Fuser`. On Windows, it's `Lota Fuser.exe`, in the folder where you installed or unpacked the fuser.

Choose an identifier that nobody else uses, under a domain of yours in place of `example.com`, and keep it. Windows and Debian take two games with one identifier for two versions of the same game.

[The fuser's program](command-line.md#the-fusers-program) lists every option, those that sign an app among them, and [Icons](files.md#icons) the files that an icon needs.

## A game with gems

If your game has a `Gemfile`, put `Gemfile` and `Gemfile.lock` in the `.lota` too. The fuser gets the gems, and the app has them inside it.

The app gets the gems that are outside every `group` in your `Gemfile`. A `group :test` or `group :development` stays out, and so does any other group. So keep each gem that a player's game needs outside every group:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# Gemfile
source "https://rubygems.org"

gem "rainbow"      # in the app

group :test do
  gem "minitest"   # not in the app
end
```
<!-- SPDX-SnippetEnd -->

If your `Gemfile` reads the Ruby version from a file such as `.ruby-version`, the fuser needs that file too. File managers hide it, and the `zip` command in [Pack it in one file](#pack-it-in-one-file) leaves it out, so add it to the `.lota` in a terminal, in the game's folder:

```sh
zip "../Sample Game.lota" .ruby-version
```

A game whose gems are all in groups that stay out needs nothing from this section.

The computer that runs the fuser needs:

- **The network,** to get the gems from where `Gemfile.lock` says.
- **A C compiler,** only for a gem that has C code and no build for your system. On macOS, run `xcode-select --install`. On Debian and Ubuntu, run `sudo apt install build-essential`. On Windows, see [Gems that compile](windows.md#gems-that-compile).
- **[Git](https://git-scm.com),** only if your `Gemfile` takes a gem from Git.

`Gemfile.lock` has to have every system that you make an app for. In the game's folder:

```sh
bundle lock --add-platform arm64-darwin x86_64-linux-gnu aarch64-linux-gnu x64-mingw-ucrt aarch64-mingw-ucrt
```

When something is missing, the fuser says what, before it writes anything:

| What the fuser says | What to do |
| --- | --- |
| The game `has a Gemfile and no Gemfile.lock` | Run `bundle install` in the game's folder, and pack `Gemfile.lock` too. |
| Its `Gemfile.lock` `doesn't lock the game's gems` for this platform | Run the `bundle lock` command in this section, and pack the game again. |
| Its `Gemfile.lock` locks another version of Lota | Use the fuser of that version, or run `bundle update lota` in the game's folder. |
| `Bundler can't read` its `Gemfile` | Pack each file that the `Gemfile` reads too, such as `.ruby-version`. |
| Its `Gemfile` asks for another Ruby | Write `ruby "~> 4.1.0"` in the `Gemfile`, and run `bundle install`. |
| Its `Gemfile` has `gem "lota"` in a group that the app doesn't get | Delete that line, and run `bundle install`. Every app has Lota. |
| It takes a gem from Git, `and this computer has no Git` | Install Git. |
| `Bundler couldn't reach a server` | Connect the computer to the network. |
| A gem's extension `did not compile` | Install the compiler that the message names, or the library that the compiler's output names. |
| Its `conf.rb` raised `LoadError` | The fuser reads `conf.rb` for the app's name, before it has the gems. Require the gem in `main.rb` instead. |

Each gem has its license. `bundle licenses` lists them, and [Licenses](how-apps-work.md#licenses) says what that means for you.

## Checking an app without a window

An app can lack something that your game had on your computer, such as a gem in a group that stayed out. To find out without playing, run the app's program with `--lota-check` as its first argument. It needs neither a display nor a sound card, so it works on a CI runner and over SSH too:

```console
$ "Sample Game-x86_64-linux/Sample Game" --lota-check
The game's code loads, and so do the app's gems: rainbow, lota.
```

It loads `conf.rb` and `main.rb`, and then each gem that the app has. When all of them load, it exits with 0. Otherwise, it says what is missing, and exits with 1.

On a Mac, the program is `Sample Game.app/Contents/MacOS/Sample Game`. On Windows, `Sample Game.exe` prints nothing in a terminal, so send what it says to a file, from Git Bash:

```sh
"Sample Game-x64-mingw-ucrt/Sample Game.exe" --lota-check > check.txt 2>&1
```

> [!NOTE]
> The check doesn't open a window, so it fails for a game that makes an image or a font as `main.rb` loads, though the app plays. Make them in `Lota.load`. It doesn't call `Lota.load`, so it can't find a file that is missing there. Play the game for that.

## Making apps in CI

You can't make a Windows app on a Mac, but a CI service has computers of each system. The fuser's program can work without a window or a desktop, so a CI job can run it for you, for every system at once, each time you release. [Making apps in CI](apps-in-ci.md) has a complete workflow for GitHub Actions, with signing.

## Share it with people who have Lota

Someone who has Lota doesn't need an app of your game. Send them the `.lota`, and they play it with `lota "Sample Game.lota"`.

Someone without a terminal can open it with Lota's app, which each [release](https://github.com/setdef/Lota/releases/latest) has for each system, under a name such as `Lota-arm64-darwin.dmg`. They start the app, and drop the `.lota` on its window. One `.lota` plays on every system, but Lota's app has no gems, so a game that needs one has to be an app of its own.

## What the fuser doesn't make

- **An AppImage, an `.rpm`, or a package for a store.** Give players on other Linux systems the `.tar.gz`.
- **An app for a phone or tablet.** [Building a game for iPhone, iPad, and Android](phones.md) shows how.
- **An app for a system that it isn't running on.** Use [CI](apps-in-ci.md).
