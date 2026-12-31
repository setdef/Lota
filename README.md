<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Lota

[![CI](https://github.com/setdef/Lota/actions/workflows/ci.yml/badge.svg?branch=trunk)](https://github.com/setdef/Lota/actions/workflows/ci.yml) [![Release](https://img.shields.io/github/v/release/setdef/Lota)](https://github.com/setdef/Lota/releases) [![License](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fsetdef%2FLota%2Ftrunk%2Flota.gemspec&search=spec%5C.license%20%3D%20%22(.*)%22&replace=%241&label=License&color=a2c93e)](https://spdx.org/licenses/AGPL-3.0-or-later.html) [![Platforms](https://img.shields.io/badge/platforms-macOS%20%7C%20Linux%20%7C%20Windows-a2c93e)](#compatibility) [![Certified Shovelware](https://justin.searls.co/img/shovelware.svg)](https://justin.searls.co/shovelware/)

## Introduction

**Lota** is a Ruby gem for making 2D games. It builds a modified version of the C++ engine that [LÖVE](https://love2d.org) games run on, and runs your game's Ruby on it instead of Lua. You get LÖVE's renderer, shaders, audio, and Box2D physics, and you write your game as plain Ruby methods.

Lota is an independent project. It is not made, endorsed, or supported by the LÖVE Development Team.

Lota is for Rubyists who want to make a 2D game in Ruby. If you have worked through a LÖVE tutorial, you already know Lota's modules and functions: they keep LÖVE's names, and a few fixed rules turn each Lua call into Ruby. `love.graphics.rectangle("fill", 10, 10, 50, 50)` becomes `Lota::Graphics.rectangle(:fill, 10, 10, 50, 50)`. A game you write in Lota behaves as the same game written for LÖVE, because both run the same engine code. To check that, [Lota's tests](doc/contributors/parity.md) run four published LÖVE games in LÖVE and their Ruby translations in Lota, on macOS and Linux, and compare every frame.

The name comes from the Lota Bowl, a classic Indian magic trick: the magician empties a brass vessel, and it fills itself again, as often as it is poured out. A game loop does the same, every frame.

### Compared with other ways to make a game in Ruby

- **[Gosu](https://www.libgosu.org/)** and **[Ruby2D](https://www.ruby2d.com/)** are Ruby gems with APIs of their own. Lota uses LÖVE's API, so LÖVE's wiki, tutorials, and example games apply once you translate the calls.
- **[DragonRuby Game Toolkit](https://dragonruby.org/)** has free and paid tiers, ships its own Ruby runtime, and exports games to the web, desktops, and (on its Pro tier) phones. Lota ships its Ruby too, Ruby 4.1, and your game can use gems from RubyGems.org. It is for desktops; a phone build is experimental, and compiles from source.
- **[LÖVE](https://love2d.org)** itself runs games written in Lua. Lota runs the same engine with Ruby in place of Lua.

## Compatibility

| Platform | Gem platform | Status |
| --- | --- | --- |
| macOS 26 or newer on Apple Silicon | `arm64-darwin` | Released |
| Linux with glibc 2.35 or newer (Ubuntu 22.04, Debian 12, Fedora 36, and later) on x86_64 | `x86_64-linux-gnu` | Released |
| Linux with glibc 2.39 or newer (Ubuntu 24.04, Debian 13, Fedora 40, and later) on arm64 | `aarch64-linux-gnu` | Released |
| Windows 11 on x64 | `x64-mingw-ucrt` | Released |
| Windows 11 on ARM64 | `aarch64-mingw-ucrt` | Released |
| iPhone and iPad with iOS or iPadOS 15 or newer, and Android 14 or newer | none | Experimental, built from source |

- Lota has a Ruby in it, 4.1.0, and your game runs on that one. It is the Ruby in the apps you make with Lota. A game that uses gems [needs a copy of it](#gems-tests-and-irb) to install them.
- To install Lota you need a Ruby of any version whose RubyGems is 3.2.3 or newer; `gem --version` prints it. The Ruby that comes with macOS has an older one. On Linux, a game with `gem "lota"` in its `Gemfile` needs RubyGems 3.3.21 or newer.
- On Linux, a game needs an X11 or Wayland desktop with OpenGL, as a LÖVE game does.
- On any other computer, such as an Intel Mac or one with Alpine Linux, `gem install` stops and lists the platforms Lota has.
- Phones and tablets have no gem yet. A game builds for them with [Fledge](https://github.com/setdef/Fledge) and a clone of Lota, as [Building a game for iPhone, iPad, and Android](doc/guide/phones.md) shows, or for iPhone and iPad from [your game's CI](doc/guide/ios-kit.md). Games have run in the iOS Simulator, on Android emulators, on real iPads and iPhones, and on one Android phone.

Every function in LÖVE's API is in Lota. A game's threads are Ruby Ractors, which Ruby still calls experimental: a thread's code runs in a Ractor of its own, and talks to the game through channels, as in LÖVE. The [changelog](CHANGELOG.md) lists what each release added.

## Installation

Install Lota from [RubyGems.org](https://rubygems.org/gems/lota):

```sh
gem install lota
lota --version
```

The last line prints `Lota` and the version you installed. RubyGems takes the gem for your platform, about 50 MB, which holds everything a game runs on: Ruby, LÖVE's engine, and the libraries it uses. Installing it compiles nothing. Your own Ruby only installs Lota and starts it, and never runs your game.

On Windows, [Making a game on Windows](doc/guide/windows.md) starts from a computer with no Ruby.

### Installing from a GitHub release

Each [GitHub release](https://github.com/setdef/Lota/releases) has the same gems, and a `SHA256SUMS` file to check them against. If you want the file itself, download the gem for your platform, check it, and install it. Set `version` to a release's number, which the releases page shows:

```sh
version=VERSION
platform=arm64-darwin   # or x86_64-linux-gnu, or aarch64-linux-gnu
curl -LO "https://github.com/setdef/Lota/releases/download/v$version/lota-$version-$platform.gem"
curl -LO "https://github.com/setdef/Lota/releases/download/v$version/SHA256SUMS"
shasum -a 256 --check --ignore-missing SHA256SUMS
gem install --local "lota-$version-$platform.gem"
```

## A first game

A Lota game is a folder. `lota path/to/game` runs the one at that path, as `love path/to/game` runs a LÖVE game, and `lota .` runs the one in the current folder. This game has two files. It slides a square across the window and quits when you press Escape.

```ruby
# conf.rb
def Lota.conf(t)
  t.window.title = "Hello, Lota"
end
```

```ruby
# main.rb
def Lota.load
  @x = 0
  puts "window #{Lota::Graphics.dimensions.join('x')}"
end

def Lota.update(dt)
  @x = (@x + 200 * dt) % Lota::Graphics.width
end

def Lota.draw
  Lota::Graphics.print("Hello from Ruby. Press Escape to quit.", 40, 40)
  Lota::Graphics.rectangle(:fill, @x, 280, 40, 40)
end

def Lota.keypressed(key)
  Lota::Event.quit if key == :escape
end
```

```console
$ lota .
window 800x600
```

An 800 by 600 window opens, titled "Hello, Lota", with the text in the top left and a white square moving to the right. It wraps around at the edge. Escape closes the window and ends the program.

- **`main.rb`** holds your game. It defines callbacks as methods on `Lota`. Each is optional, and Lota passes a callback only as many arguments as it declares, so `def Lota.keypressed(key)` receives the key alone.
- **`conf.rb`** is optional. Its `Lota.conf(t)` runs before the window opens, to set the window's size and title, name your save folder (`t.identity = "asteroids"`), or turn modules off (`t.modules.physics = false`). The settings keep LÖVE's names.
- **Other Ruby files** sit beside `main.rb`, and `require "player"` loads `player.rb` from the game's folder.
- **Assets** such as images, fonts, and sounds go anywhere in the folder, and Lota reads a file name relative to it.

| Callback | When Lota calls it |
| --- | --- |
| `Lota.load(arguments)` | Once, after `main.rb` loads |
| `Lota.update(dt)` | Every frame, with the seconds since the last frame |
| `Lota.draw` | Every frame, after `update`, on a window cleared to the background color |
| `Lota.keypressed(key, scancode, isrepeat)` | When a key goes down, with the key as a Symbol, such as `:escape` |
| `Lota.mousepressed(x, y, button)` | When a mouse button goes down |
| `Lota.resize(width, height)` | When the window changes size |
| `Lota.quit` | When the game is about to quit; return `true` to keep it running |

The rest of LÖVE's callbacks work the same way, under LÖVE's names.

## The next things you reach for

Most games need the same few things beyond a rectangle. With an image at `images/ship.png` and a sound at `sounds/laser.wav` in the game folder, this `main.rb` draws shapes in a color, prints text in a font of your choosing, draws the ship and moves it with the arrow keys, follows the mouse, plays a sound on a click, and remembers how many shots you fired from one run to the next:

```ruby
# main.rb
def Lota.load
  @ship = Lota::Graphics::Image.new("images/ship.png")
  @laser = Lota::Audio::Source.new("sounds/laser.wav", :static)
  Lota::Graphics.font = Lota::Graphics::Font.new(24)
  @x = 400
  shots, = Lota::Filesystem.read("shots.txt")   # nil when there is no such file
  @shots = shots.to_i
end

def Lota.update(dt)
  @x -= 200 * dt if Lota::Keyboard.down?(:left)
  @x += 200 * dt if Lota::Keyboard.down?(:right)
end

def Lota.draw
  mouse_x, mouse_y = Lota::Mouse.position
  Lota::Graphics.color = 1, 1, 0
  Lota::Graphics.line(@x, 300, mouse_x, mouse_y)
  Lota::Graphics.circle(:fill, mouse_x, mouse_y, 8)
  Lota::Graphics.color = 1, 1, 1
  Lota::Graphics.draw(@ship, @x, 300)
  Lota::Graphics.print("Shots: #{@shots}", 20, 20)
end

def Lota.mousepressed(x, y, button)
  return unless button == 1

  @laser.clone.play   # a copy, so shots overlap
  @shots += 1
end

def Lota.quit
  Lota::Filesystem.write("shots.txt", @shots.to_s)
  false
end
```

Three things in it differ from Lua.

- **A function that can return several values always returns an Array**, on success and on failure. `Lota::Filesystem.read` returns `[contents, size]` or `[nil, message]`, so `shots, = ...` takes the first. An Array is always true in Ruby, even `[nil, message]`, so where Lua writes `if love.filesystem.write(...) then`, write `if Lota::Filesystem.write(...).first`.
- **Setters are writers.** `love.graphics.setColor(1, 1, 0)` is `Lota::Graphics.color = 1, 1, 0`, and getters drop `get`: `love.graphics.getWidth()` is `Lota::Graphics.width`.
- **LÖVE's names for things are Symbols.** `"left"`, `"static"`, and `"escape"` are `:left`, `:static`, and `:escape`.

[Your first game](doc/guide/first-game.md) builds a whole one, step by step.

For whole games to read, Lota's repository holds Ruby translations of four published LÖVE games, which its CI runs frame for frame against the originals: the [arkanoid tutorial](test/games/arkanoid), [Gravity-Wars](test/games/gravity_wars), [KleleAtoms](test/games/klele_atoms), and [FLASH-BLIP](test/games/flash_blip).

## Gems, tests, and irb

Your game can use gems. List them in a `Gemfile` in the game's folder:

```ruby
# Gemfile
source "https://rubygems.org"

gem "rainbow"

group :test do
  gem "minitest"
end
```

Install them with Ruby 4.1.0 from release 1.4.0 of [outfit-rb/builds](https://github.com/outfit-rb/builds), the same build as the Ruby in Lota. [Outfit's guide](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/install-with-mise.md) installs it with [mise](https://mise.jdx.dev), for one project or for your whole computer. Write `version = "1.4.0"` where the guide has `"latest"`. Then, in the game's folder:

```sh
bundle install
lota .
```

If another Ruby wrote your `Gemfile.lock`, run `bundle _4.1.4_ update --bundler` first. Otherwise, Bundler switches to the version that `Gemfile.lock` lists, and an older one can fail on Ruby 4.1. Bundler 4.1.4 comes with Ruby 4.1.0.

`lota` asks the `ruby` that your shell finds in the game's folder where its gems are, so run `lota` in the same shell as `bundle install`. When a gem is missing, `lota` says which, and what to run. A game without a `Gemfile` has Lota and Ruby's standard library, and doesn't need another Ruby.

That Ruby also runs your tests and `irb`:

```sh
bundle exec ruby test/player_test.rb   # a test
bundle add chunky_png                  # another gem for the game
irb                                    # try something out
```

Lota's modules exist only in a game that `lota` runs, and `require "lota"` fails anywhere else, so test the rules of your game as plain Ruby, and the classes that call Lota inside Lota. [Testing a game](doc/guide/testing.md) shows how to do both, and how to have a script play the whole game.

You don't list Lota itself, since Lota is what runs the game. To say which version of Lota your game is for, add `gem "lota", "VERSION"` to the `Gemfile`, run `bundle install`, and then `bundle exec lota .`, which runs that version.

## Coming from LÖVE

A few fixed rules turn each LÖVE name into Lota's, so a tutorial line reads as Lota code without a lookup. These rows cover most lines:

| LÖVE (Lua) | Lota (Ruby) |
| --- | --- |
| `function love.update(dt)` | `def Lota.update(dt)` |
| `love.graphics.rectangle("fill", x, y, w, h)` | `Lota::Graphics.rectangle(:fill, x, y, w, h)` |
| `love.graphics.newImage("ship.png")` | `Lota::Graphics::Image.new("ship.png")` |
| `love.audio.newSource("laser.wav", "static")` | `Lota::Audio::Source.new("laser.wav", :static)` |
| `love.graphics.getDimensions()` | `Lota::Graphics.dimensions` |
| `love.graphics.setColor(1, 1, 0)`, `love.graphics.getColor()` | `Lota::Graphics.color = 1, 1, 0`, `Lota::Graphics.color` |
| `love.mouse.setPosition(x, y)` | `Lota::Mouse.position = x, y` |
| `x, y = love.mouse.getPosition()` | `x, y = Lota::Mouse.position` |
| `love.keyboard.isDown("space")` | `Lota::Keyboard.down?(:space)` |
| `if love.filesystem.write(name, text) then` | `if Lota::Filesystem.write(name, text).first` |
| `love.window.setMode(800, 600, {resizable = true})` | `Lota::Window.set_mode(800, 600, resizable: true)` |
| `love.graphics.push()` ... `love.graphics.pop()` | `Lota::Graphics.push { ... }` |
| `body:applyForce(fx, fy)` | `body.apply_force(fx, fy)` |

In short: modules keep their names, and a module's `new…` functions become `Class.new`; getters drop `get`; setters become writers; predicates drop `is` and gain `?`; names LÖVE uses as strings become Symbols; option tables become keyword arguments; paired calls such as `push` and `pop` gain a block form; and method names become snake_case. `lota` works anywhere as another name for `Lota`, so `def lota.update(dt)` reads as `function love.update(dt)` does. [Translating LÖVE code](doc/guide/translating.md) has every rule, and the places where Ruby and Lua differ.

## Saved files

LÖVE's filesystem reads from your game's folder and writes to a save folder. Lota names the save folder after your game's folder, or after `t.identity` if `conf.rb` sets one:

| System | Save folder |
| --- | --- |
| macOS | `~/Library/Application Support/Lota/<identity>` |
| Linux | `$XDG_DATA_HOME/lota/<identity>`, or `~/.local/share/lota/<identity>` |
| Windows | `%APPDATA%\Lota\<identity>` |

LÖVE's `love` program saves in the same places, in a `LOVE` folder (`love` on Linux) instead of `Lota`. An app that the Lota Fuser makes of a game ([below](#sharing-a-game)) saves where a fused LÖVE game saves, in `<identity>` directly under the same folder, without `Lota`: `%APPDATA%\<identity>` on Windows, for one. `Lota::Filesystem.save_directory` returns the path.

## Errors

When your game raises an error, Lota prints it with its Ruby backtrace and shows LÖVE's error screen in the game's window: the error and backtrace in white on blue. Press Ctrl+C to copy them. Press Escape or close the window to quit, with exit status 1. To show something else, define `Lota.errorhandler(error)`, as a LÖVE game defines `love.errorhandler`.

## Sharing a game

A player needs neither Ruby nor Lota to play your game. The Lota Fuser makes it into an app that they download and run, as LÖVE fuses a game into an executable of its own. The fuser is an app too, for macOS, Windows, and Linux, in [each release](https://github.com/setdef/Lota/releases/latest).

1. Put your game in one file. Compress what is in its folder into a `.zip`, with `main.rb` at the top, and name the file `Sample Game.lota`.
2. Drop the `.lota` on the fuser's window. The app goes beside it, as an archive and as an installer: a `.dmg` on macOS, a setup program on Windows, or a `.deb` on Linux.

[Sharing a game](doc/guide/sharing.md) has each step, and what a game with gems needs.

The app is for the system that the fuser runs on. A CI service can make the apps for every system from a tag, signed with your identity, with the fuser's program:

```console
$ "Lota Fuser" --build "Sample Game.lota" dist --identifier com.example.SampleGame --app-version 1.0.0
/home/you/dist/Sample Game-x86_64-linux.tar.gz
/home/you/dist/Sample Game-x86_64-linux.deb
```

[Making apps in CI](doc/guide/apps-in-ci.md) has the whole job for GitHub Actions.

## Documentation

| Resource | Description |
| --- | --- |
| [lota.setdef.com/docs](https://lota.setdef.com/docs/) | The documentation site: this README, the guides, the API reference, the changelog, and the example games, for `trunk` and for each release from 0.1.2 on |
| [`sig/`](sig) | The API reference in the source, with each method's types, for reading on GitHub. Most entries name the LÖVE function they translate |
| [The guides](doc/guide/README.md) | A map of every guide, by what you want to do |
| [Your first game](doc/guide/first-game.md) | A small game, built from an empty folder to an app that you can give away |
| [Translating LÖVE code](doc/guide/translating.md) | Every naming rule, and how Lota differs from Lua where Ruby has no equivalent |
| [Sharing a game](doc/guide/sharing.md) | Making an app that players install, with or without gems, and checking it |
| [Making apps in CI](doc/guide/apps-in-ci.md) | A GitHub Actions job that makes and signs an app for every system, and leaving files out of it |
| [The command line](doc/guide/command-line.md) | What `lota`, the fuser's program, and an app's program take |
| [Testing a game](doc/guide/testing.md) | Tests of your game's rules in plain Ruby, tests that run inside Lota, and a run of the whole game by a script |
| [Making a game on Windows](doc/guide/windows.md) | Installing Lota on Windows, and the gems of a game that compile there |
| [Building a game for iPhone, iPad, and Android](doc/guide/phones.md) | The experimental phone build by hand, on devices, and for the App Store and Google Play. [Building an iPhone and iPad kit in CI](doc/guide/ios-kit.md) has the kit that your game's CI can call |
| [Performance](doc/guide/performance.md) | What a frame costs in Lota beside LÖVE, and what to do when a game is slow |
| [LÖVE's wiki](https://love2d.org/wiki/Main_Page) | What each function does. Look up a Lota method under its LÖVE name |
| [CHANGELOG](CHANGELOG.md) | What changed in each release |
| [Agent skill](skills/lota-gamedev/SKILL.md) | A skill for coding agents that write Lota games: where the API is documented, what differs on phones, and how to test and ship. It is in the installed gem (`gem contents lota \| grep SKILL.md`). `gh skill install setdef/Lota lota-gamedev` installs it from the latest release, and `npx skills add setdef/Lota@vVERSION` from the release numbered `VERSION` |
| [Releases](https://github.com/setdef/Lota/releases) | The gems, Lota's app and the fuser, and their checksums |
| [RubyGems.org](https://rubygems.org/gems/lota) | The gems that `gem install lota` takes |

## Reporting problems

Ask questions and report problems on the [Lota forum](https://forum.setdef.com/c/lota). Include the smallest `main.rb` that shows the problem, what it printed, what `lota --version` prints, and your operating system and its version. GitHub Issues are open to the project's collaborators only.

Report a vulnerability privately, as [SECURITY.md](SECURITY.md) says, never on the forum.

To send a patch, post it on the forum, or email it with `git send-email` to `replies+lota@forum.setdef.com`. [git-send-email.io](https://git-send-email.io) shows how to set that up.

## Contributing

To build Lota from source, run its checks, or change it, start with [doc/contributors/development.md](doc/contributors/development.md).

## Copyright & License

Lota is copyright 2026, setdef. The code is [AGPL-3.0-or-later](LICENSES/AGPL-3.0-or-later.txt), and the documentation is [CC-BY-SA-4.0](LICENSES/CC-BY-SA-4.0.txt). LÖVE is [Zlib](https://github.com/love2d/love/blob/main/license.txt), © LÖVE Development Team.

Some parts of this program, and of its gems, come from other sources under their own licenses, and their copyright belongs to their owners. Each file says which, by the [REUSE Specification – Version 3.3](https://reuse.software/spec-3.3/). In an installed gem, `libexec/app/NOTICES.txt` has the notices of Lota, LÖVE's engine, and the libraries it uses, with the text of each license, and `libexec/notices` has those of Ruby.

The gem has FreeType in it, which Lota uses under the [FreeType License](ext/lota/licenses/LICENSE-FTL.txt). As that license asks of a binary distribution: the software is based in part of the work of the FreeType Team.

Lota is an independent project. It is not made, endorsed, or supported by the LÖVE Development Team. It builds a modified version of LÖVE's engine.

## How Lota is made

I use three words for how code and prose comes to exist. Code or prose I wrote, I typed by hand, with nothing generated. Code or prose I wrought, an AI agent generated while I iterated with it, and I reviewed every change before committing it, so I take responsibility for every diff. Code or prose I requested, an agent built with little or no review from me, in the style of a "dark factory."

Lota is requested, and agent reviews and deterministic tests & quality checks stand in for human review. [declare-ai.org](https://declare-ai.org/1.0.0/total.html)
