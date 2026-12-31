<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Sharing a Game

A player should not need Ruby, Lota, or a terminal to play your game. `lota fuse` builds the game into an app they download and run, as LÖVE fuses a game into an executable of its own. It hands the game to [Fledge](https://github.com/setdef/Fledge), which packages a Ruby program with a Ruby of its own. This page covers what it writes, what it needs, every option, and how it treats your files and your gems, then how to check an app without a window, how to hand your game, as one file, to someone who has Lota, how the fuser makes that file into an app with no terminal, how a CI pipeline does the same with a release's downloads, and where a fused game's output goes.

## The command

Run it in the game's folder, or name the folder:

```console
$ lota fuse path/to/game --identifier com.example.SampleGame
dist/Sample Game-x64-mingw-ucrt.zip
dist/Sample Game-x64-mingw-ucrt-setup.exe
Built the app for x64-mingw-ucrt only. Run lota fuse on each platform you ship for.
```

## What a player gets

Fledge builds for the computer it runs on, so build each platform's app on that platform: on a Mac for macOS, on Windows for Windows, on Linux for Linux. A player gets:

| Platform | What `lota fuse` writes in `dist` |
| --- | --- |
| macOS 26 or newer | `NAME.app`, in a `.tar.gz` and a `.dmg` |
| Windows 11 | `NAME.exe` and what it needs, in a `.zip`, and a `-setup.exe` that installs it without an administrator |
| Linux | A folder with `NAME` and a desktop entry, in a `.tar.gz`. It needs glibc 2.35 or newer on x86_64 (Ubuntu 22.04, Debian 12), as Fledge's warnings about Lota's libraries say while it builds, and 2.39 or newer on arm64 (Ubuntu 24.04, Debian 13) |

The app's name is `conf.rb`'s `t.window.title`, or else `t.title`, or else the game folder's name. It saves under `t.identity`, or under the game folder's name, as `lota` does. `lota fuse` writes the project it builds from in `dist/fuse-project`, and the game goes in it under `game/<identity>`. Fledge runs from a Gemfile of its own beside it, in `dist/fuse-tools`, so it is none of the app's gems.

## What you need

To fuse a game, you need:

- Lota, installed as [the README](../../README.md#installation) shows. The app gets the Lota that fuses it, and the same Ruby.
- The network. The first time, `lota fuse` has Bundler download Fledge from [RubyGems.org](https://rubygems.org/gems/fledge), about 30 MB, and Fledge downloads its runtime for your platform from GitHub, about as much. Each says so first, and checks what arrives against the SHA-256 that its publisher gave. They stay in `lota/fledge` and `fledge` in your `XDG_CACHE_HOME`, or in `.cache` in your home folder, for the next build. Bundler also asks RubyGems.org for your gems' checksums on each build.
- A C compiler, only if your game has a gem with a C extension and no build for your platform. On macOS, `xcode-select --install` installs one; on Debian and Ubuntu, `sudo apt install build-essential`; on Windows, set one up as [Making a game on Windows](windows.md#gems-that-compile) shows.
- [Git](https://git-scm.com), only if your `Gemfile` takes a gem from Git.

## Options

The options:

- `--identifier ID` is the reverse-DNS name macOS and Windows know the app by, such as `com.example.SampleGame`. Without it the app gets `com.example.<identity>`, a placeholder: replace it before you ship.
- `--app-version VERSION` is the app's version, such as `1.0.0`; without it, Fledge's `0.0.0`. A game's `t.version` names the version of LÖVE it was written for, so it never becomes the app's.
- `--icon PATH` gives the app the icon files at `PATH` in the game's folder, without their extension, as Fledge takes them: `--icon icons/icon` for `icons/icon.icns` (macOS), `icons/icon.ico` (Windows), and `icons/icon-16.png` to `icons/icon-512.png` (Linux). Without it the app has no icon of its own.
- `--sign IDENTITY` signs the app, as Fledge's `--sign` does: a signing identity from your keychain on macOS, a certificate's SHA-1 thumbprint on Windows. Unsigned, Gatekeeper and SmartScreen warn the people who download it.
- `--sign-command COMMAND` signs a Windows app with a command of your own instead, as Fledge's `--sign-command` does, for a certificate kept in a cloud or hardware service: Fledge runs `COMMAND` through `cmd.exe` for each program and library, the uninstaller, and the setup program, with the file's path in place of `%1`, or after `COMMAND` if it has no `%1`. Given neither option on Windows, Fledge takes the command from `FLEDGE_SIGN_COMMAND`.
- `--notarize PROFILE` has Apple notarize the macOS app that `--sign` signed with a Developer ID Application identity, and staples Apple's ticket to it, as Fledge's `--notarize` does, with the credentials that `xcrun notarytool store-credentials PROFILE` stored in your keychain. It waits for Apple, usually minutes.
- `--exclude PATTERN` leaves paths out of the app; see [Leaving files out](#leaving-files-out). Give it as often as you like.
- `--out DIR` writes to `DIR` instead of `dist`.
- `LOTA_FLEDGE_REF`, an environment variable, names another release of Fledge to build with, such as `0.37.0`. [RubyGems.org](https://rubygems.org/gems/fledge) has those from 0.36.0 on. Lota's gem has to load in that release's Ruby, so keep to one with Ruby 4.1.

`--sign` and `--sign-command` together, or `--notarize` without `--sign`, stop `lota fuse` before it writes anything. Fledge refuses `--sign-command` on any system but Windows, `--notarize` on any but macOS or with the ad hoc identity `-`, and an app Apple will not notarize, and `lota fuse` stops after Fledge says why.

## Leaving files out

The app holds your game's folder as it is, but for `.git`, `.bundle`, `vendor/bundle`, and `vendor/cache`, which it always leaves out. To leave out more, such as a server's code, your tests, and your docs, give `--exclude` a pattern for each:

```console
$ lota fuse path/to/game --exclude server --exclude 'test/**' --exclude doc
dist/Sample Game-x64-mingw-ucrt.zip
Left out 3 paths of the game: doc, server, test/a_test.rb
Built the app for x64-mingw-ucrt only. Run lota fuse on each platform you ship for.
```

A pattern is a glob relative to the game's folder, matched as Ruby's `File.fnmatch` does with `FNM_PATHNAME`, `FNM_EXTGLOB`, and `FNM_DOTMATCH`. So `*` stays within a folder, `**/` crosses folders (`**/*.psd`), `{a,b}` picks one of two (`*.{psd,xcf}`), and `*` matches dotfiles too, because someone who writes `assets/*` means the `.DS_Store` in it. Quote a pattern with a star, so your shell hands it to `lota fuse` as written. A path that matches is left out whole: `server` leaves out the folder `server` at the top of the game, with everything in it, but not `lib/server`. A pattern that ends in a slash (`doc/`) matches folders only. `test/**` is everything in `test`, as `fnmatch` reads it, so it leaves an empty `test` folder. `lota fuse` reads no file of patterns, and it prints the paths it left out. A pattern that matches nothing is reported, but does not stop the build. One that would leave out `conf.rb` or `main.rb`, which the game needs to start, stops it before it writes anything, as every error of `lota fuse` does, with exit status 1.

`lota fuse` leaves out nothing else on its own, but on a computer without Git, the app has no `.gitignore` files. The app carries what your `.gitignore` ignores, such as assets a tool builds, and your dotfiles and your tools' files: `.gitignore`, `.gitattributes`, an editor's settings, mise's `mise.local.toml`. Name each with `--exclude`, and look in `dist/fuse-project/game` after a build to see what went in. Keep one of them: the file your Gemfile's `ruby file:` line names, such as `.ruby-version`, `.tool-versions`, or `mise.toml`. Bundler reads it as `lota fuse` locks the game's gems, so a pattern that would leave it out, or the folder it is in, stops the build before it writes anything, as one that names `main.rb` does.

## Your gems

If your game has a `Gemfile`, the app ships the gems of its default group, the ones outside every `group`, with what they need, at the versions its `Gemfile.lock` locks. Any other group stays out, whatever its name. To ship one too, name it in Bundler's `with` in the game's folder, as in `bundle config set --local with sound`. When a build leaves a group out, Fledge says so, and gives a command that begins `fledge bundle config set`: run it in your game's folder, as `bundle config set`. `lota fuse` reads `with`, and `without`, as Bundler reads them there: from the game's `.bundle/config`, then `BUNDLE_WITH` and `BUNDLE_WITHOUT`, then your own. It builds from your Gemfile and lockfile, and adds Lota if your Gemfile does not ask for it. Before it builds, it checks that:

- a `Gemfile.lock` is beside the `Gemfile`. Run `bundle install` in the game's folder, [with the Ruby your game's gems are for](../../README.md#gems-tests-and-irb), to write one.
- the lockfile locks the platform you build on. Run `bundle lock --add-platform x64-mingw-ucrt` (or your platform) in the game's folder; a gem that only `vendor/cache` holds needs that platform's `.gem` file there first.
- the lockfile locks this version of Lota, if it locks Lota at all.

Fledge then checks that your Gemfile's `ruby` line, if it has one, admits the Ruby of Fledge's runtime. Fledge 0.37.1, the Fledge `lota fuse` builds with, has Ruby 4.1.0 on every platform. A line that asks for another Ruby, such as a preview of 4.1.0, stops the build. To admit every Ruby 4.1, write:

```ruby
# Gemfile
ruby "~> 4.1.0"
```

Gems come from where your lockfile says: RubyGems.org, Git, a folder inside the game, or the game's `vendor/cache`, whose gems for other platforms stay out of the app. A `gem "lota"` in your `Gemfile` changes nothing in the app: it holds Lota once, without the Ruby that the gem you installed has in it. Bundler only locks them; it installs none. Fledge fetches each gem the app ships and checks it against your lockfile's checksum.

Bundler is one of those gems when your lockfile's `BUNDLED WITH` has another version than Lota's Ruby has, since the app runs the Bundler that your lockfile names, as `bundle exec` does. Lock your gems with [the Ruby you install them with](../../README.md#gems-tests-and-irb), and the two are the same. When they differ, and the lockfile has no checksum for Bundler, Fledge stops with `Gemfile.lock has no checksum for bundler (VERSION)`. Then lock the gems with the Bundler that Ruby 4.1.0 has, 4.1.4, in the game's folder, and fuse again:

```console
$ bundle _4.1.4_ update --bundler
```

A shipped gem with a C extension and no build for your platform compiles once, on your computer, for the app's Ruby. A gem in a group the app leaves out never compiles. When a gem doesn't compile, `lota fuse` stops after the compiler's output names it. An extension compiles for the computer it compiles on, which is one more reason to build each platform's app on that platform.

Your other gems go into the app whole, with the license files their packages hold, whatever their licenses. What those licenses ask of you when you give the app to people is yours to honor, as with any Ruby program you ship: `bundle licenses` lists the license each gem declares, and a gem whose package leaves out its license text, which a license such as MIT asks you to keep with every copy, needs it added to the notices you ship.

## Checking an app without a window

An app can lack something your game had on your computer, such as a gem in a group that stayed out. Before you hand the app out, run its program with `--lota-check` as the first argument. It works for every app made with `lota fuse` or the fuser, over SSH and on a CI runner too, since it needs neither a display nor a sound card:

```console
$ "dist/Sample Game-x86_64-linux/Sample Game" --lota-check
The game's code loads, and so do the app's gems: lota, rainbow.
```

The program loads `conf.rb` and `main.rb`, and then each gem that your `Gemfile` lists and the app ships, as `Bundler.require` loads them, so it passes over one with `require: false`. It exits with 0 when all of them load. When something is missing, or your code raises an error, it says what on standard error and exits with 1:

```console
$ "dist/Sample Game-x86_64-linux/Sample Game" --lota-check
The game's code or one of its gems doesn't load:
[...] cannot load such file -- rainbow (LoadError)
```

The check doesn't call `Lota.load` or draw a frame, so a file or a gem that your game requires later isn't checked. Nor is there a window for `main.rb` to use as it loads: a line at its top such as `PLAYER = Lota::Graphics::Image.new("player.png")` works when you play, and fails the check. Move such lines into `Lota.load`.

On macOS the program is `Sample Game.app/Contents/MacOS/Sample Game`, and on Windows `Sample Game.exe`, which prints nothing in a console. Send what it says to a file there, from Git Bash:

```console
$ "dist/Sample Game-x64-mingw-ucrt/Sample Game.exe" --lota-check > check.txt 2>&1
```

Only an app reads `--lota-check`, and only as its first argument. Anywhere else, your game gets it, as it gets every argument that LÖVE doesn't read.

## Notices

Every app carries a notices file, `app/NOTICES.txt`, in the folder beside the app's program (in `NAME.app/Contents/Resources` on macOS). It states Lota's license, AGPL-3.0-or-later, and names each library Lota's gem for that platform carries, compiled into Lota's extension or beside it, with its version where it is known, its licenses, and its notices of copyright. It gives FreeType's credit in the words FreeType's license asks for, says where OpenAL Soft's source archive is in the app, and ends with the text of each license it names. `lota fuse` writes it on every build from the very gem the app ships, and stops on a Lota gem that does not carry what it needs. Fledge's own `notices/NOTICES.txt`, beside it, covers Ruby and the rest of the runtime.

## A game in one file

Someone who has Lota can play your game from one file, as someone who has LÖVE plays a `.love`. Zip the game's folder, with `main.rb` at the top of the zip rather than inside a folder of its own, and rename the zip `NAME.lota`. Then:

```console
$ lota "Sample Game.lota"
```

The game sees the archive as LÖVE's game sees a `.love`: `Lota::Filesystem` reads the archive, `Lota::Filesystem.source` names it, and the game saves under the archive's name, `Sample Game` here, unless `conf.rb` sets `t.identity`. Its Ruby, though, runs from a copy: the first time, Lota unpacks the whole archive into a folder named for the archive's contents, in `~/.cache/lota/games` on Linux (or under `XDG_CACHE_HOME`), `~/Library/Caches/Lota/games` on macOS, and `%LOCALAPPDATA%\Lota\Cache\games` on Windows, and plays it from there, as it plays a folder. So `require`, `require_relative`, `__dir__`, and `File` work as they do in your folder. The next time, it plays from that copy, unless the archive has changed or the copy is missing a file. Deleting the folder is safe; Lota unpacks the archive again.

Lota refuses an archive it cannot unpack the same way everywhere, before it writes anything, and names the entry at fault: one that would land outside the folder, such as `../main.rb`; two names that differ only by case, which Windows and macOS cannot tell apart; a name Windows forbids, with `< > : " | ? * \` or a control character in it, ending in a dot or a space, or one of Windows' device names, such as `CON` or `aux.txt`; native code, a `.so`, `.bundle`, `.dll`, or `.dylib`, which LÖVE cannot load from a `.love` either; and a symbolic link. On Windows, where long paths are not enabled, it also refuses an entry whose path in the cache would be longer than 259 characters.

Someone without Ruby plays a `.lota` with Lota's app, as someone without a terminal plays a `.love` with LÖVE's. Open the `.lota` with the app: on macOS, `open -a path/to/Lota.app "Sample Game.lota"` opens it as Finder's Open With does, through Launch Services; on Linux and Windows a desktop hands the path of a file opened with the app to its program, so give the path to the program:

```console
$ "Lota-x86_64-linux/Lota" "Sample Game.lota"
```

A game's folder opens the same way. Started with nothing, the app shows its "no game" screen; drop a `.lota` or a game's folder on its window, and the game starts in its place, as on LÖVE's. On Windows, dropping a game on the window has not been tried yet. The app plays a game as `lota` does, from the same cache folder, unfused, and saving where `lota` saves it, and it holds Lota, Ruby, and Ruby's standard library, and no other gems. It is `Lota.app` on macOS, `Lota.exe` on Windows, and `Lota` on Linux, in their archives and installers, as `lota fuse` writes a game's, and it carries the version of the Lota it holds. Each release of Lota since 0.8.0 carries the app for each desktop, as `Lota-arm64-darwin.dmg`, `Lota-x64-mingw-ucrt-setup.exe`, and the like, each with its line in the release's `SHA256SUMS`. From a clone of Lota, `bundle exec rake "player[pkg/lota-VERSION-PLATFORM.gem]"` builds it into `dist/player`, as `lota fuse` builds a game, with the gem that `bundle exec rake package:native` builds.

On Android, Lota's app plays a `.lota` that you tap in a file manager, a browser's downloads, or a message, or that you share to it, and opened by itself shows its "no game" screen, which says to open or share a `.lota`. A `.lota` opened while a game runs reaches that game as `Lota.filedropped`, as LÖVE's app passes on a file. Android has no type for `.lota`, so it offers Lota's app for other files of unknown type too, and the app shows that it can't load them. No release carries the Android app yet. Build it from a clone of Lota, set up as [the phone guide](phones.md#what-you-need) says for Android, and install it on a phone with USB debugging on, or on an emulator:

```sh
bundle exec rake android:deps
bundle exec rake android:player
adb install -r dist/android-player/project/dist/Lota-android/build/outputs/apk/debug/*.apk
```

That APK is signed with your Android SDK's debug key. The task also writes a release APK, which is unsigned, for you to sign as [the phone guide](phones.md#android) shows.

## Making an app with no terminal

The fuser is an app that makes a `.lota` into an app of its own, with no Ruby, Git, compiler, or network on the computer. [A game with gems](#a-game-with-gems) needs more. Open the `.lota` with the fuser: on macOS choose Lota Fuser in Finder's Open With, or run `open -a "Lota Fuser" "Sample Game.lota"`; on Windows and Linux, open it with the fuser as the desktop opens a file with an app, or on Windows drop it on `Lota Fuser.exe`, either of which hands the file to the fuser's program. Or drop the `.lota` on the fuser's window. The window shows what the fuser made: the app goes beside the `.lota`, in an archive and an installer. [What the fuser writes](#what-the-fuser-writes) lists them, and says which to give a player. Games dropped while one is made wait their turn. The fuser refuses what `lota` refuses in a `.lota` before it writes anything, and says why. It holds everything that a build needs, Fledge and a runtime among it. The app it makes:

- holds the game as plain files, without its `.gitignore` files, with Lota, Ruby's standard library, and the gems that the game's `Gemfile` asks for;
- runs only on the system it was made on;
- is named and saves as `lota fuse` would name it and save it. An app made by dropping a game has the placeholder identifier `com.example.<identity>`, no version, no icon of its own, and no signature of yours. Give the fuser's program the options in [Making apps in CI](#making-apps-in-ci) for those.

Each release of Lota since 0.8.0 carries the fuser for each desktop beside Lota's app, its files named with a period for the space, as `Lota.Fuser-arm64-darwin.dmg`, since GitHub renames a file whose name has a space; unpacked, it is `Lota Fuser`. From a clone of Lota, you can build it with the gem that `bundle exec rake package:native` builds there:

```console
$ bundle exec rake "fuser[pkg/lota-VERSION-PLATFORM.gem]"
```

It builds as `lota fuse` builds a game, so it needs the network, and writes the fuser into `dist/fuser`, as `lota fuse` writes an app into `dist`: `Lota Fuser.app` on macOS, `Lota Fuser.exe` on Windows, and `Lota Fuser` on Linux, in their archives and installers. The fuser's program also makes an app with no window, given `--build`, the `.lota`, and, if you like, the folder to write to, and prints each path it wrote. On macOS the program is `Lota Fuser.app/Contents/MacOS/Lota Fuser`:

```console
$ "Lota Fuser-x86_64-linux/Lota Fuser" --build "$HOME/Games/Sample Game.lota"
/home/you/Games/Sample Game-x86_64-linux.tar.gz
```

The window prints what it shows too, each time it changes, so a fuser started from a terminal says there what it made.

## Making apps in CI

You can't build for Windows on your Mac, but a CI service has a runner of each system. The fuser's program makes an app with no window and no desktop, from a release's download: the runner needs no Ruby, Lota, or Fledge, and no compiler unless [one of the game's gems](#a-game-with-gems) does.

The program takes `--build`, then the `.lota`, the folder to write to if it isn't the `.lota`'s own, and these options, which mean what `lota fuse`'s [options](#options) of the same names mean:

| Option | What it gives the app |
| --- | --- |
| `--identifier ID` | Its identifier. Without it, the placeholder `com.example.<identity>`: replace it before you ship. |
| `--app-version VERSION` | Its version. Without it, `0.0.0`. |
| `--icon PATH` | The icon files at `PATH` in the game, without their extension. |
| `--sign IDENTITY` | A signature: a keychain identity on macOS, a certificate's thumbprint on Windows. |
| `--sign-command COMMAND` | A signature on Windows from a command of yours, which gets each file's path in place of `%1`. |
| `--notarize PROFILE` | On macOS, Apple's ticket for the app that `--sign` signed. |

It prints each path it wrote on standard output, and exits with 1, saying why, when it can't make the app. Signing a Linux app is refused, since Linux checks no signature.

> [!WARNING]
> The fuser of Lota 0.8.0 ignores every option and makes an unsigned app under the placeholder identifier, with exit status 0, and the fuser of Lota 0.9 doesn't write a Windows setup program. To tell which you have, run the program with `--build` alone: a fuser that writes the installer of every system says so in what it prints. The CI job checks this before it builds.

### What the fuser writes

The fuser writes the same files whether you drop a game on it or run it in CI:

| System | The installer, for most players | The archive |
| --- | --- | --- |
| macOS | `NAME-arm64-darwin.dmg`, from which a player drags the app to Applications | `NAME-arm64-darwin.tar.gz` |
| Windows | `NAME-x64-mingw-ucrt-setup.exe` or `NAME-aarch64-mingw-ucrt-setup.exe`, which installs the game for the player who runs it, without an administrator, and adds it to the Start menu and to Windows' list of installed apps | `NAME-x64-mingw-ucrt.zip` or `NAME-aarch64-mingw-ucrt.zip` |
| Linux | `NAME-x86_64-linux.deb` or `NAME-aarch64-linux.deb`, which installs on Debian, Ubuntu, and systems based on them, and adds the game to the desktop's menu | `NAME-x86_64-linux.tar.gz` or `NAME-aarch64-linux.tar.gz`, for other distributions |

A player with the archive unpacks it and runs the program in it. Beside each file is its SHA-256, in a file whose name ends in `.sha256`.

Give the app an identifier of your own before you hand an installer out. Windows and Debian know an installed app by its identifier, and take a second game under the same one for another version of the first.

The fuser doesn't write an AppImage or an `.rpm`.

### A CI job

This GitHub Actions workflow makes a game's apps for every desktop platform. Save it as `.github/workflows/apps.yml` in your game's repository, with the game in its `game` folder, and change the name, identifier, and version. The name is your game's `t.window.title`, or its `t.title`, since the fuser names the app for that. It signs with the certificates in your repository's secrets, and makes unsigned apps while you have none.

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```yaml
name: Apps

on:
  push:
    tags: ["v*"]
  workflow_dispatch:

permissions:
  contents: read

jobs:
  app:
    name: App for ${{ matrix.platform }}
    strategy:
      fail-fast: false
      matrix:
        include:
          - { runner: macos-26, platform: arm64-darwin, archive: tar.gz }
          - { runner: ubuntu-24.04, platform: x86_64-linux, archive: tar.gz }
          - { runner: ubuntu-24.04-arm, platform: aarch64-linux, archive: tar.gz }
          - { runner: windows-2025, platform: x64-mingw-ucrt, archive: zip }
          - { runner: windows-11-arm, platform: aarch64-mingw-ucrt, archive: zip }
    runs-on: ${{ matrix.runner }}
    timeout-minutes: 45
    env:
      NAME: "Sample Game"
      IDENTIFIER: com.example.SampleGame
      APP_VERSION: "1.0.0"
      HAS_APPLE_CERTIFICATE: ${{ secrets.MACOS_CERTIFICATE != '' }}
      HAS_WINDOWS_CERTIFICATE: ${{ secrets.WINDOWS_CERTIFICATE != '' }}
    defaults:
      run:
        shell: bash
    steps:
      - uses: actions/checkout@v7

      - name: Download the fuser and check it
        run: |
          archive="Lota.Fuser-${{ matrix.platform }}.${{ matrix.archive }}"
          release="https://github.com/setdef/Lota/releases/latest/download"
          curl --fail --location --silent --show-error --retry 5 --max-time 600 \
            --remote-name "$release/$archive" --remote-name "$release/SHA256SUMS"
          grep "  $archive\$" SHA256SUMS | sha256sum --check -
          if [ "$RUNNER_OS" = Windows ]; then unzip -q "$archive"; else tar -xzf "$archive"; fi

      # The .lota holds what you committed in game/, byte for byte.
      - name: Zip the game
        run: git -c core.autocrlf=false archive --format=zip --output="$NAME.lota" HEAD:game

      - name: Import the Developer ID and the notary key
        if: runner.os == 'macOS' && env.HAS_APPLE_CERTIFICATE == 'true'
        env:
          CERTIFICATE: ${{ secrets.MACOS_CERTIFICATE }}
          CERTIFICATE_PASSWORD: ${{ secrets.MACOS_CERTIFICATE_PASSWORD }}
          NOTARY_KEY: ${{ secrets.NOTARY_KEY }}
          NOTARY_KEY_ID: ${{ secrets.NOTARY_KEY_ID }}
          NOTARY_ISSUER: ${{ secrets.NOTARY_ISSUER }}
        run: |
          keychain="$RUNNER_TEMP/signing.keychain-db"
          password=$(openssl rand -hex 24)
          printf '%s' "$CERTIFICATE" | base64 --decode > "$RUNNER_TEMP/certificate.p12"
          # security reads these from standard input, so no password is an
          # argument that another process could list.
          security -i <<KEYCHAIN
          create-keychain -p $password "$keychain"
          set-keychain-settings -lut 21600 "$keychain"
          unlock-keychain -p $password "$keychain"
          import "$RUNNER_TEMP/certificate.p12" -k "$keychain" -P "$CERTIFICATE_PASSWORD" -T /usr/bin/codesign
          set-key-partition-list -S apple-tool:,apple: -s -k $password "$keychain"
          list-keychains -d user -s "$keychain" login.keychain-db
          default-keychain -s "$keychain"
          KEYCHAIN
          rm "$RUNNER_TEMP/certificate.p12"
          identity=$(security find-identity -p codesigning "$keychain" |
            sed -n 's/.*"\(Developer ID Application: .*\)".*/\1/p' | head -n 1)
          [ -n "$identity" ] || { echo "the certificate holds no Developer ID Application identity" >&2; exit 1; }
          echo "IDENTITY=$identity" >> "$GITHUB_ENV"

          printf '%s\n' "$NOTARY_KEY" > "$RUNNER_TEMP/notary.p8"
          xcrun notarytool store-credentials notary --key "$RUNNER_TEMP/notary.p8" \
            --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"
          rm "$RUNNER_TEMP/notary.p8"
          echo "NOTARY_PROFILE=notary" >> "$GITHUB_ENV"

      - name: Import the code-signing certificate
        if: runner.os == 'Windows' && env.HAS_WINDOWS_CERTIFICATE == 'true'
        shell: pwsh
        env:
          CERTIFICATE: ${{ secrets.WINDOWS_CERTIFICATE }}
          CERTIFICATE_PASSWORD: ${{ secrets.WINDOWS_CERTIFICATE_PASSWORD }}
        run: |
          $file = Join-Path $env:RUNNER_TEMP 'certificate.pfx'
          [IO.File]::WriteAllBytes($file, [Convert]::FromBase64String($env:CERTIFICATE))
          $password = ConvertTo-SecureString $env:CERTIFICATE_PASSWORD -AsPlainText -Force
          $certificate = Import-PfxCertificate -FilePath $file -CertStoreLocation Cert:\CurrentUser\My -Password $password
          Remove-Item $file
          "IDENTITY=$($certificate.Thumbprint)" >> $env:GITHUB_ENV

      - name: Make the app
        run: |
          folder="Lota Fuser-${{ matrix.platform }}"
          case "$RUNNER_OS" in
            macOS) fuser="$folder/Lota Fuser.app/Contents/MacOS/Lota Fuser" ;;
            Windows) fuser="$folder/Lota Fuser.exe" ;;
            *) fuser="$folder/Lota Fuser" ;;
          esac
          # An earlier fuser ignores the options or writes no Windows setup
          # program, so stop rather than ship less than you asked for.
          usage=$("$fuser" --build 2>&1 || true)
          case "$usage" in
            *"a setup program on Windows"*) ;;
            *) echo "this release's fuser doesn't write every installer; use a later release of Lota" >&2; exit 1 ;;
          esac
          options=(--identifier "$IDENTIFIER" --app-version "$APP_VERSION")
          [ -z "${IDENTITY:-}" ] || options+=(--sign "$IDENTITY")
          [ -z "${NOTARY_PROFILE:-}" ] || options+=(--notarize "$NOTARY_PROFILE")
          "$fuser" --build "$NAME.lota" dist "${options[@]}"

      # The app loads its code, and opens no window.
      - name: Check the app
        run: |
          app="dist/$NAME-${{ matrix.platform }}"
          case "$RUNNER_OS" in
            macOS) program="$app/$NAME.app/Contents/MacOS/$NAME" ;;
            Windows) program="$app/$NAME.exe" ;;
            *) program="$app/$NAME" ;;
          esac
          status=0
          "$program" --lota-check > check.txt 2>&1 || status=$?
          cat check.txt
          exit "$status"

      - uses: actions/upload-artifact@v7
        with:
          name: app-${{ matrix.platform }}
          # dist holds the unpacked app too; keep what people download.
          path: |
            dist/*.tar.gz
            dist/*.zip
            dist/*-setup.exe
            dist/*.dmg
            dist/*.deb
          if-no-files-found: error
```
<!-- SPDX-SnippetEnd -->

The job downloads Lota's newest release. To stay on one, put `download/` and the release's tag in place of `latest/download`.

Run it from the Actions tab, or push a tag such as `v1.0.0`. Each job keeps its platform's archives and installers as an artifact to download.

> [!WARNING]
> On Windows, keep the step that runs the fuser in `bash`. PowerShell starts a windowed program such as `Lota Fuser.exe` and goes on without waiting for it, so the job would upload before the app is made.

### A game with gems

If your game's `Gemfile` asks for gems, the fuser puts them in the app, whether you drop the game on it or run it in CI. Zip `Gemfile` and `Gemfile.lock` with the game, as the CI job does when you have committed both. The app gets the gems that one from `lota fuse` gets: [Your gems](#your-gems) says which, and how to ship another group. For that, zip the game's `.bundle/config` too, or set `BUNDLE_WITH` where the fuser runs.

A game without a `Gemfile`, or whose `Gemfile` lists only your tools, in groups that no app gets, needs nothing that this section lists.

The computer that runs the fuser needs:

- The network, for the servers that `Gemfile.lock` lists. The fuser says which gems it is about to get, and keeps nothing that it downloads.
- A C compiler, only for a gem with a C extension and no build for the system. [What you need](#what-you-need) says how to install one. On Windows, [Making a game on Windows](windows.md#gems-that-compile) shows it.
- [Git](https://git-scm.com), only if your `Gemfile` takes a gem from Git, in any group.

`Gemfile.lock` has to lock every system that you ship for. In the game's folder:

```console
$ bundle lock --add-platform arm64-darwin x86_64-linux-gnu aarch64-linux-gnu x64-mingw-ucrt aarch64-mingw-ucrt
```

When something is missing, the fuser makes no app, and its window, or standard error in CI, says what to do:

| What the fuser says | What to do |
| --- | --- |
| The game `has a Gemfile and no Gemfile.lock` | Run `bundle install` in the game's folder, and zip `Gemfile.lock` too. |
| Its `Gemfile.lock` `doesn't lock the game's gems` for this platform | Run the `bundle lock` command in this section, and zip the game again. |
| Its `Gemfile.lock` locks another version of Lota | Use the fuser of that version, or run `bundle update lota` in the game's folder. |
| Its `Gemfile` asks for another Ruby | Write `ruby "~> 4.1.0"` in the `Gemfile`, and run `bundle install`. |
| Its `Gemfile` has `gem "lota"` in a group that the app doesn't get | Delete that line, and run `bundle install`. Every app has Lota. |
| It takes a gem from Git, `and this computer has no Git` | Install Git. |
| `Bundler couldn't reach a server` | Connect the computer to the network. |
| A gem's extension `did not compile` | Install the compiler that the message names, or the library that the compiler's output names. |
| Its `conf.rb` raised `LoadError` | The fuser reads `conf.rb` for the app's name, before it has the gems. Require the gem in `main.rb` instead. |

> [!WARNING]
> A game's `conf.rb` and `Gemfile` are Ruby, and the fuser runs both to make the app. A gem that compiles runs code too. Make apps only of games that you trust.

### Signing secrets

Add these to your repository's secrets. With none of a system's secrets, its app is unsigned, and macOS and Windows warn the people who download it.

| Secret | What it holds |
| --- | --- |
| `MACOS_CERTIFICATE` | Your Developer ID Application certificate and its key, exported from Keychain Access as a `.p12`, in Base64 (`base64 -i certificate.p12`) |
| `MACOS_CERTIFICATE_PASSWORD` | The password you exported it with, without quotation marks or backslashes |
| `NOTARY_KEY`, `NOTARY_KEY_ID`, `NOTARY_ISSUER` | An App Store Connect API key: the text of its `.p8` file, its key ID, and its issuer ID |
| `WINDOWS_CERTIFICATE` | Your code-signing certificate and its key, as a `.pfx` in Base64 |
| `WINDOWS_CERTIFICATE_PASSWORD` | The `.pfx`'s password |

A certificate kept in a signing service or on a hardware token has no file to import. Leave out the import step, and add `--sign-command` with your service's command to the options on Windows.

## What the game prints

A fused game prints where its program's output goes: the terminal that started it, a pipe, or a file. Into a pipe or a file, Ruby holds what the game prints until its buffer fills or the game ends, as LÖVE holds a Lua game's, so a game that is killed loses what it had not yet written. To have each line written as it is printed, put this at the top of `conf.rb`, which Lota loads before anything else of your game's:

```ruby
$stdout.sync = true
```

On Windows the app opens no console, so what the game prints goes nowhere.

## Restarting, and what is missing

A fused game restarts as LÖVE's does: `Lota::Event.restart` ends it, and the app runs it again in the same process, with `Lota.restart` holding the value, as `lota` and `bundle exec lota` do. What the game's own files defined is gone in the new run, but what it changed outside them stays, such as a method it added to a built-in class or a gem it loaded.

What a fused game does not do yet: `lota fuse` builds no phone app; [the phone guide](phones.md) builds one with Fledge directly, or with the iOS kit from your game's CI. The app turns YJIT on, on every desktop.
