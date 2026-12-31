# Shipping a Lota game

## For a player

`lota fuse path/to/game` turns a game folder into an app for the platform you
run it on, through [Fledge](https://github.com/setdef/Fledge): a folder and
archive, and on macOS and Windows an installer. See the [sharing guide](https://github.com/setdef/Lota/blob/trunk/doc/guide/sharing.md)
for what each platform needs installed and the exact options
(`--out`, `--identifier`, `--icon`, `--app-version`, `--sign`,
`--sign-command`, `--notarize`, `--exclude`).

Things a game author should know:

- `lota fuse` ships Lota, the game's folder, and the gems of the default
  group of the game's `Gemfile`, at the versions its `Gemfile.lock` locks. To
  ship another group too, name it in Bundler's `with` for the game's folder
  (`bundle config set --local with GROUP`). `lota fuse` refuses a Gemfile with no `Gemfile.lock` beside it
  (run `bundle install`), a lockfile that does not lock the platform
  being built (run `bundle lock --add-platform PLATFORM`, with that
  platform's `.gem` in `vendor/cache` for a gem only `vendor/cache` holds), and a lockfile that locks another version of Lota than the one
  running `lota fuse`. The game's Gemfile need not ask for Lota; `lota fuse`
  adds the library, without the Ruby inside the installed gem.
- Pure-Ruby gems, gems from RubyGems.org, Git, a folder inside the game, and
  the game's `vendor/cache` all ride along. Bundler only locks them; Fledge
  compiles a shipped gem with a C extension and no build for the platform
  on the building computer, which needs a C compiler for such a gem alone:
  Xcode's command line tools on macOS (`xcode-select --install`), a C compiler and
  `make` on Linux (`build-essential`), MSYS2's on Windows (the
  [Windows guide](https://github.com/setdef/Lota/blob/trunk/doc/guide/windows.md)).
  Without one, `lota fuse` fails and says what to install. A gem of a
  group that stays out of the app never compiles. Build each platform's app on that
  platform: an extension compiles for the computer it compiles on.
- Each gem ships whole, with the license files its package holds; honoring
  each gem's license (`bundle licenses` lists them) is the game author's
  job, and a gem whose package leaves out its license text needs it added
  to the notices the author ships.
- A game folder's `.git`, `.bundle`, `vendor/bundle`, and `vendor/cache` are
  left out of the app's copy of the game; the gems in `vendor/cache` go to
  the build, not the game folder. Of the game's Bundler settings, only
  `with` and `without` reach the build; others in its `.bundle/config`
  (such as `build.NAME` options for an extension) do not.
- `--exclude PATTERN` (repeatable) leaves paths out of the app's copy of the
  game, besides those above. A pattern is a glob relative to the game's
  folder (`File.fnmatch` with `FNM_PATHNAME`, `FNM_EXTGLOB`, `FNM_DOTMATCH`):
  `server` leaves out that folder whole, `doc/` matches folders only,
  `'test/**'` leaves out everything in `test`, and `*` matches dotfiles.
  `lota fuse` refuses (exit status 1) a pattern that would leave out
  `conf.rb` or `main.rb`, warns of one that matches nothing, and reads no
  ignore file.
- The app saves under your `t.identity`, as LÖVE's fused game does.
- The identifier is a reverse-DNS name (`com.example.Game`); the default is a
  placeholder: set your own before you ship.
- Unsigned apps trigger Windows SmartScreen and macOS Gatekeeper prompts; that
  is expected until you sign.
- Give an app's program `--lota-check` as its first argument to check, with no
  window or display, that `conf.rb`, `main.rb`, and the app's gems load. It
  exits with 1 and says what is missing. It never calls `Lota.load`, and it
  fails on an image or font made at the top of `main.rb`: make those in
  `Lota.load`.
- A fused game restarts as LÖVE's does: `Lota::Event.restart` runs the game
  again in the same process, and `Lota.restart` holds the value.

## In CI

The fuser app each release publishes makes an app of a `.lota` (the game
folder zipped, `main.rb` at its top) with no Ruby on the runner:
`"Lota Fuser" --build game.lota dist`, with `--identifier`, `--app-version`,
`--icon`, `--sign`, `--sign-command`, and `--notarize`. It writes an archive and an
installer: a `.dmg`, a `-setup.exe`, or a `.deb`. Zip the game's
`Gemfile` and `Gemfile.lock` too, and the app gets the gems that one from
`lota fuse` gets. Those need the network, and a C compiler for a gem with no
build for the system. When it can't get a gem, it writes no app and says what
to do. It refuses a `conf.rb` that requires a gem. Start from the complete
GitHub Actions job in the [sharing guide](https://github.com/setdef/Lota/blob/trunk/doc/guide/sharing.md#making-apps-in-ci).
The fuser of Lota 0.8.0 ignores those options and exits 0 with an unsigned
app, and the fuser of 0.9 writes no `-setup.exe`; one that writes every
installer says "a setup program on Windows" when run with `--build` alone.

## Phones and tablets

Experimental. Lota's iOS and iPadOS build has run in the Simulator on CI and an
Android build has run on an emulator; a game's own build has run on a real iPad
and iPhone, and Lota's Android host has started on one real Android phone
without crashing, which is all that has been tried on an Android device. `lota fuse` builds no phone app: follow the phone guide
([doc/guide/phones.md](https://github.com/setdef/Lota/blob/trunk/doc/guide/phones.md)),
which builds one with Fledge from a clone of Lota, and tell the person plainly
what has and has not run on real hardware (its last section). A phone build
needs the platform's tools (Xcode for iOS; a JDK, the Android SDK,
and the NDK for Android) on a machine you build on. An app needs iOS or iPadOS
15, or Android 14, or newer.

## Licence

Lota is AGPL-3.0-or-later, and a commercial licence for a proprietary game is
sold at https://www.setdef.com/lota. Its gem carries LÖVE's engine (Zlib) and
the libraries it uses under their own licences, recorded in the gem's
`REUSE.toml` and `LICENSES/`; a proprietary game must still honor those (for
example OpenAL Soft's LGPL: keep it replaceable). `lota fuse` writes
`app/NOTICES.txt` into every app, naming those libraries and Lota's license
with their texts; ship it with the app as `lota fuse` wrote it. Whether the AGPL fits how a
game ships is a question for the game's owner and their lawyer, and for Lota's
copyright holder if the game's terms need anything else; do not answer it for
them, and do not suggest that a flag or setting changes Lota's license.
