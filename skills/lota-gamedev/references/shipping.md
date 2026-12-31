# Shipping a Lota game

The Lota Fuser makes a game into an app that a player installs, with Ruby,
Lota, and the game's gems inside. Each
[release of Lota](https://github.com/setdef/Lota/releases/latest) has it for
every desktop system, as `Lota.Fuser-PLATFORM`. The computer that
runs it doesn't need Ruby. It makes an app only for the system it runs on.

Choose by what the person has:

- **No terminal, or one system:** they drop the game on the fuser's window.
  Point them to the
  [sharing guide](https://github.com/setdef/Lota/blob/trunk/doc/guide/sharing.md).
- **A repository, or players on several systems:** set up CI. This is the
  default for a game that will have more than one release.
- **A phone or tablet:** see "Phones and tablets".

## Pack the game

A `.lota` is the game's folder zipped, with `main.rb` at its top. Everything in
it goes into the app, as plain files that a player can read. So leave out tests,
notes, working files, and secrets. From the game's folder:

```sh
zip -r "../Sample Game.lota" . -x "test/*" ".*" "*/.*"
```

- Zip the files, not their folder. The fuser makes an app even when `main.rb`
  isn't at the top, and that app only shows an error. `--lota-check` finds it.
- Set `t.identity` and `t.window.title` in `conf.rb` first. The app is named
  for the title, and saves under the identity. Changing the identity after a
  release loses the players' saves.
- Lota refuses a `.lota` with native code (`.so`, `.dll`, `.bundle`, `.dylib`),
  a symbolic link, two names that differ only by case, or a name that Windows
  can't have.

## Make the app without a window

```sh
"Lota Fuser" --build "Sample Game.lota" dist \
  --identifier com.example.SampleGame --app-version 1.0.0 --icon icons/icon
```

- On macOS, the program is `Lota Fuser.app/Contents/MacOS/Lota Fuser`. On
  Windows, run `Lota Fuser.exe` from Git Bash: PowerShell doesn't wait for it.
- It writes an archive, and an installer: a `.dmg`, a `-setup.exe`, or a `.deb`.
  It prints their paths, and exits with 1, saying why, when it can't make the app.
- Ask the person for the identifier, under a domain of theirs. It's permanent:
  Windows and Debian take two games with one identifier for two versions of the
  same game. Without `--identifier`, the app gets a placeholder that begins with
  `com.example`.
- `--icon icons/icon` needs `icons/icon.icns` on macOS, `icons/icon.ico` on
  Windows, and at least one of `icons/icon-16.png` to `icons/icon-512.png` on
  Linux.
- `--sign`, `--sign-command`, and `--notarize` sign the app. Unsigned apps
  start only after the player gets past a warning on macOS and Windows.
- The fuser of Lota 0.8 ignores these options and exits with 0, and that of 0.9
  doesn't write a `-setup.exe`. One that writes every installer says "a setup program
  on Windows" when it's run with `--build` alone.

[The command line](https://github.com/setdef/Lota/blob/trunk/doc/guide/command-line.md)
lists every option.

## In CI

Start from the complete GitHub Actions workflow in
[Making apps in CI](https://github.com/setdef/Lota/blob/trunk/doc/guide/apps-in-ci.md),
which makes, checks, and signs an app for each system. Don't write one from
nothing. To leave files out there, mark them `export-ignore` in the game's
`.gitattributes`.

## A game with gems

Put `Gemfile` and `Gemfile.lock` in the `.lota`. The app gets the gems outside
every group, so move a gem that the game needs out of its group.

- `Gemfile.lock` has to have every platform that gets an app: `bundle lock
  --add-platform arm64-darwin x86_64-linux-gnu aarch64-linux-gnu x64-mingw-ucrt
  aarch64-mingw-ucrt`.
- The computer that makes the app needs the network, and a C compiler for a gem
  that has C code and no build for the system. The fuser says what is missing,
  and doesn't write an app.
- Require gems in `main.rb`, never in `conf.rb`. The fuser reads `conf.rb`
  before it has them, and refuses the game.
- The `Gemfile` needn't list Lota.
- The command in "Pack the game" leaves out hidden files. If the `Gemfile` reads one,
  such as `.ruby-version`, add it: `zip "../Sample Game.lota" .ruby-version`.

## Check the app

Run the app's program with `--lota-check` as its first argument. It loads
`conf.rb`, `main.rb`, and the app's gems, with no window or display, and exits
with 1 when something is missing. On Windows, send its output to a file.

It never calls `Lota.load`, so it can't find a missing image. It fails when
`main.rb` makes an image or a font as it loads, though the app plays: make those
in `Lota.load`.

## Phones and tablets

Experimental. An app needs iOS or iPadOS 15, or Android 14, or newer, and a
person has to try it on a real device before anyone promises it to players.

- **iPhone and iPad, from a GitHub repository:** the
  [iOS kit](https://github.com/setdef/Lota/blob/trunk/doc/guide/ios-kit.md)
  builds an Xcode project in CI.
- **Android, or by hand:** the
  [phone guide](https://github.com/setdef/Lota/blob/trunk/doc/guide/phones.md)
  needs a clone of Lota, and Xcode, or the Android SDK and NDK.

Read [What differs on a phone](https://github.com/setdef/Lota/blob/trunk/doc/guide/phone-behavior.md)
before you design input, sound, or quitting.

## Licenses

Lota is AGPL-3.0-or-later. setdef sells a commercial license at
https://www.setdef.com/lota. The app has the notices of Lota, the engine, and
its libraries in `app/NOTICES.txt`, and Ruby's in `notices/`: leave both where
they are. `bundle licenses` lists what the game's gems declare.

Whether the AGPL fits how a game ships is a question for the game's owner and
their lawyer. Don't answer it for them, and don't suggest that a setting changes
Lota's license.
