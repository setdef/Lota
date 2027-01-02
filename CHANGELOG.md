<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->
# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Lota is on [RubyGems.org](https://rubygems.org/gems/lota), so `gem install lota` installs it on every platform that has a gem. Each release's gems go there by themselves, minutes after they are on GitHub.

### Changed

- Lota's app, the fuser, and the apps that the fuser makes are built with Fledge 0.37.2 and run on Ruby 4.1.0 from release 1.4.0 of [outfit-rb/builds](https://github.com/outfit-rb/builds), where they ran on release 1.3.0's. `lota` still takes the gems that you installed with release 1.3.0's Ruby, so you don't have to install them again. A phone project takes the same Fledge with `gem "fledge", "0.37.2", group: :development`.
- Lota is built on LÖVE's commit `185bfc24c`, from 2027-01-01, where it was built on `b7fab9f65`, from 2026-12-29. Games behave the same on both, since LÖVE changed only its copyright notices. The notices in an app that the fuser makes say `2006-present LOVE Development Team`, as LÖVE's do.
- A phone build that downloads Lota's prebuilt engine or extension says so on standard error before each request, with the file, the address it asks, and the folder that keeps it. It said nothing until the download ended.
- The gem `lota`, and each app, no longer hold Lota's phone hosts, the other files that only a phone build reads, or the signatures of Lota's internal code. On Windows, the longest path that Lota adds to an app is 35 characters shorter, so fewer folders are too deep for one.

### Removed

- **Breaking:** `lota fuse`. `lota` takes what `love` takes, and `lota fuse` runs the game in a folder named `fuse`, or says what to do instead. The fuser makes the same apps, from the game in one file, on a computer that has neither Ruby nor Lota. Zip the game's folder as a `.lota`, download the fuser from the release, and drop the `.lota` on it, or run its program with `--build GAME.lota` ([Sharing a game](doc/guide/sharing.md), [The fuser's program](doc/guide/command-line.md#the-fusers-program)). For each option of `lota fuse`:
  - `--identifier`, `--app-version`, `--icon`, `--sign`, `--sign-command`, and `--notarize` are options of the fuser's program, with the same values.
  - For `--out DIR`, give the fuser's program the folder after the `.lota`. Without one, the app goes in the folder of the `.lota`, where `lota fuse` wrote to `dist`.
  - For `--exclude PATTERN`, leave the files out of the `.lota`. `git archive` leaves out what your `.gitattributes` marks `export-ignore` ([Leave files out of the app](doc/guide/apps-in-ci.md#leave-files-out-of-the-app)).
  - Nothing replaces the variable `LOTA_FLEDGE_REF`. The fuser builds with the Fledge that is in it, so to build with another, use the fuser of another release of Lota.

### Fixed

- A `conf.rb` that sets `t.renderers` or `t.excluderenderers` prints LÖVE's deprecation notice, replaced by `t.graphics.renderers` or `t.graphics.excluderenderers`, as `love.conf`'s does. Lota used the setting and printed nothing.
- For a game named by a Ruby file that doesn't exist, as `lota menu.rb` can name one, the error says to add that file. It said to add `main.rb`.
- A phone build that can't download Lota's prebuilt engine or extension leaves the address's user, password, query, and fragment out of its errors and retry notices, which printed them. It refuses an address that it can't read without quoting it.
- On Windows, when the folder that you make an app in is too deep for the app's files, the fuser says so before it builds, and what to do. It stopped with `makensis could not write`.
- The fuser refuses a `.lota` with no `main.rb` at its top, as when you compress the game's folder rather than what is in it, and says what to compress. It made an app that showed only an error.
- The iOS kit has a symbolic link to a folder of your repository as that folder. It stopped with `Errno::EISDIR`.
- The iOS kit stops at a link that leads outside your game's repository, and says which one. It put the file that the link led to in the kit.
- The iOS kit refuses a `display_name` with a control character, and says what a name may hold. It stopped with an error from inside Ruby.
- `Lota::Data.pack` raises `unsigned overflow` for a number such as `2.0**64` in an unsigned integer of fewer than 8 bytes, as LÖVE does. It packed the number's low bytes.

## [0.10.0] - 2026-12-31

### Added

- On a computer that Lota has no build for, `gem install` lists the platforms that it has builds for.
- When your `Gemfile.lock` lacks a platform that Lota has a build for, `bundle install` and `fledge build` give the command that adds it.
- On Windows, an app turns YJIT on, as it does on macOS and Linux.
- An app checks itself without a window: give its program `--lota-check` first, and it loads the game's `conf.rb` and `main.rb` and the app's gems, says what is missing, and exits with 1 if anything is ([Checking an app without a window](doc/guide/sharing.md#checking-an-app-without-a-window)).
- The fuser writes the installer that players expect on each system, whether you drop a game on it or run it in CI: a `-setup.exe` that needs no administrator on Windows, and a `.deb` on Linux, as it writes a `.dmg` on macOS. `--deb` changes nothing now, and you can leave it out.
- The fuser makes an app of a game with its gems in it, from a `.lota` with the game's `Gemfile` and `Gemfile.lock`, where it made one that stopped at the first gem it required. That needs the network, and a C compiler for a gem with no build for the system. When the fuser can't get a gem, it says which, and what to do ([A game with gems](doc/guide/sharing.md#a-game-with-gems)).

### Changed

- **Breaking:** The gem `lota` is an app with Ruby 4.1.0 in it, and `lota` runs every game on that Ruby, with YJIT on. Any Ruby whose RubyGems is 3.2.3 or later can install it, so you don't need Ruby 4.1, or [Outfit](https://github.com/outfit-rb/builds)'s build of it, for Lota, unless your game uses gems. To move a game:
  - Uninstall the old gem with `gem uninstall lota`, and install the new one with `gem install --local`, as before.
  - If your game has a `Gemfile`, keep it in the game's folder, the one with `main.rb`. Install Ruby 4.1.0 from release 1.3.0 of [outfit-rb/builds](https://github.com/outfit-rb/builds), [with mise](https://github.com/outfit-rb/.github/blob/trunk/docs/how-to/install-with-mise.md) for one, and in that folder run `bundle _4.1.4_ update --bundler`, with that Ruby's Bundler, and then `bundle install`. `lota .` then runs the game with its gems. Lota never uses the gems of another build of Ruby.
  - Lota itself needn't be in the `Gemfile`. If it is, delete the old `lota` gem from `vendor/cache`, install the new one with that Ruby too, and run `bundle update lota`. `bundle exec lota .` then runs the version that `Gemfile.lock` has.
  - If your game uses gems and has no `Gemfile`, write one. Without one, a game has Lota and Ruby's standard library alone: not a gem that you installed with `gem install`, nor one that comes with Ruby, such as `rake`.
  - Run your tests and `irb` with that Ruby. `require "lota"` fails there, since Lota is only in a game that `lota` runs. [Testing a game](doc/guide/testing.md) shows how to test the classes that call Lota inside Lota.
- **Breaking:** On Linux for ARM64, Lota needs glibc 2.39 or later, where it needed 2.35. Ubuntu 24.04 and Debian 13 have it.
- **Breaking:** `lota` runs a `.lota` and a single Ruby file with Lota and Ruby's standard library alone, whatever gems your Ruby has.
- `lota fuse` ships the Lota that you run it with, never a gem of Lota's from the game's `vendor/cache`.
- **Breaking:** An app has Ruby 4.1.0. If your `Gemfile` has a `ruby` line for a preview, write `ruby "~> 4.1.0"`. If your `Gemfile.lock` lists `stringio (3.2.1.dev)` or `strscan (3.1.9.dev)`, which no gem server has, run `bundle update` with the names of those it lists.
- **Breaking:** `lota fuse`, Lota's app, and the fuser build with Fledge 0.37.1, from 0.31.0. [Fledge's changelog](https://github.com/setdef/Fledge/blob/v0.37.1/CHANGELOG.md) lists what else changes in an app, such as what `String#crypt` takes on each system.
- **Breaking:** An app gets the gems of the default group of your game's `Gemfile` alone, where it got every group but `development` and `test`. If your game needs another group, name it in Bundler's `with` in the game's folder, as in `bundle config set --local with sound`.
- **Breaking:** An Android app needs Android 14 or later, where it needed Android 8. If a host of your own sets a `minSdk` below 34 in its `build.gradle`, take that line out.
- **Breaking:** A phone project takes Fledge from RubyGems.org, as `gem "fledge", "0.37.1", group: :development`, in place of the line with `git:` and `tag:`. The `development` group keeps it out of the app, so Fledge doesn't need a separate `Gemfile` for that.
- **Breaking:** An iOS project no longer has `FledgeRuby.xcframework`, and Xcode makes the frameworks of Ruby's and Lota's libraries as it builds. If a host of your own lists `FledgeRuby.xcframework` in a `project.yml`, `fledge ios project` refuses it and says what to write. The iOS kit has `FledgeRuby/` and `Libraries/` in place of `FledgeRuby.xcframework` and `Frameworks/`.
- **Breaking:** `LOTA_FLEDGE_REF` names a release of Fledge, by its tag or its number, from 0.36.0 on. `lota fuse` refuses a commit or a branch.
- `lota fuse` needs neither Git nor a C compiler for a game with no gem to compile. Bundler downloads Fledge from RubyGems.org the first time, checks it, and keeps it in `~/.cache/lota/fledge`.
- The fuser holds Fledge and the runtime of the apps it makes, so an app it makes no longer holds Fledge, and is smaller than the fuser. It never needs Git, and leaves a game's `.gitignore` files out of the app.
- `fledge ios project` doesn't need XcodeGen for Lota's iOS host.
- Lota is built on LÖVE's commit `b7fab9f65`, from 2026-12-29, where it was built on `ffdd3f481`, from 2026-12-22.
- The signatures in the gem's `sig/`, which Steep and RBS read, declare what a game can call, and are valid on their own. Those of Lota's internal code are in `sig/_internal/`, which RBS skips. `Lota::Object` and `Lota::Data` take no type argument.
- `Lota::VERSION` in a clone of the repository, and in a gem built from one, is the last release's version, where it was `0.0.1.dev`.

### Removed

- **Breaking:** A game can no longer reach the constants and methods that only Lota's own code uses, and Ruby raises NameError for them. Your callbacks and the constants you define in `Lota` work as before. Call these instead:
  - `Lota::Event.poll`, `Lota::Event.push`, and your callbacks themselves, such as `Lota.keypressed(:space)`, for `Lota::Callbacks`.
  - `Lota.restart` and `Lota::Event.restart` for `Lota::Restart`.
  - `Fiddle::Pointer.new` for `Lota::Pointer`.
  - `Lota::Boot#call`, which goes on to run the game, for `Lota::Boot#init`, and nothing for `Lota::Boot#configure`, `Lota::Boot#read_settings`, `Lota::Boot#settings`, `Lota::Boot#directory`, and `Lota::Boot.folder_identity`. `Lota.conf` receives the settings that they gave.
  - `Lota::Boot.new(nil)` for `Lota::Boot.no_game`, and `Lota::Boot.new`, which decodes a `file://` URI, for `Lota::Boot.uridecode`. Nothing for `Lota::Boot::MODULES`.
  - `Lota::Thread::Channel#push` and `pop` for `Lota::Thread.carry`, `Lota::Thread.share`, `Lota::Thread.receive`, and `Lota::Thread::Carried`, and `Lota::Thread::Thread#start` for `Lota::Thread::Thread::Body`.
  - `Lota::Boot` for `Lota::Arg`, `Lota::Archive`, and `Lota::NoGame`, which it uses to start a game.
  - Lota's methods themselves for `Lota::ArgumentCount`, `Lota::EngineClasses`, `Lota::EnumName`, `Lota::ListArgument`, `Lota::Lua`, `Lota::Variant`, `Lota::Data::Packing`, `Lota::Graphics::RenderTargets`, `Lota::Graphics::TextureSettings`, and `Lota::Settings::UnknownSettings`, which read what a game passes to them.
  - The commands `lota` and `lota fuse` for `Lota::CLI` and `Lota::Fuse`, and the fuser's program with `--build` for `Lota::Fuser`, from a script of yours too. Both ways to make an app write what `Lota::Notices` gave, in the app's `NOTICES.txt`.
  - Lota's modules, such as `Lota::Graphics`, for `Lota::Native`, `Lota.deprecation_output=` and `Lota.deprecation_output?` for `Lota::Deprecation`, and nothing for `Lota::ErrorMessage`, which writes Lota's names into LÖVE's error messages.
  - `Lota::Audio::Effect.members` for `Lota::Audio::EFFECT_SETTINGS`.
  - Nothing for `Lota::Filesystem::BINARY_MAGIC`, `Lota::Filesystem::WRONG_MODE`, `Lota::Graphics::SCREENSHOT_TARGETS`, `Lota::Thread::CHANNEL_EXPECTED`, `Lota::Thread::START_EXPECTED`, and `Lota::Thread::NO_POINTER`, which hold parts of Lota's error messages and a mark that compiled Ruby starts with.
- **Breaking:** Lota's app no longer holds the tools with which `fledge build --from` made an app of a copy of it, since Fledge no longer has `--from`. The fuser makes an app of a `.lota`.

### Fixed

- The fuser's window shows the paths of the app it made, or the end of the reason why it couldn't make one. On Linux, Fledge's warnings filled the window and hid both.
- A phone build of Lota's gem with Fledge 0.35.0 or later compiles for iOS. It stopped, and said that `vendor/love` was missing.
- On Vulkan, a texture wrapped with `:clampzero` reads as transparent past its edges, as on OpenGL and Metal. It could read as opaque black.
- **Breaking:** In a thread's code, `Math`, `Thread`, `Object`, and `Data` are Ruby's, as in your game's other files. They were `Lota::Math` and the like. If a thread's code has a name of Lota's without `Lota::`, such as `Timer`, write `Lota::Timer`.
- `Lota::Graphics::GraphicsBuffer#format` raises `ThreadError` off the main thread, as the class's other methods do.
- `Lota::Physics::MouseJoint#bodies` returns the Body that the joint pulls, and `nil` for the second. It raised `FrozenError`.
- With Lota's signatures, Steep accepts what a game does right:
  - Your callbacks, `Lota.load` among them, with whichever parameters they take. Steep reports a name that isn't a callback's. To have it check the parameters' types too, declare your callbacks in your game's signatures. The reference of `Lota::DefaultCallbacks` has each one's types. In `Lota.conf`, Steep checks the settings' names and types.
  - Several results at once, such as `x, y = body.position`. Steep took each for one that could be `nil`. Steep 2.2.1 still reports results passed on with a splat, such as `rectangle(:fill, 0, 0, *Lota::Graphics.dimensions)`, so give them names first.
  - `lota.graphics` and the other lowercase names of modules, without a check for `nil`. If you turn a module off and want Steep to say where you use it, write `implicitly_returns_nil!` in your `Steepfile`.
  - A lambda or a `Method` for a World's callbacks and contact filter, a file dialog, a screenshot, and `Lota::Event.modal_draw_callback=`.
  - The String that `Lota::Data` returns when you name the container `:string`, and the Shapes and Joints in a World's or a Body's lists, which are never `nil`.
- The signature of `Lota::Audio::Effect#highlimit` says `true` or `false`, which is what it returns, and not a Float.
- Pushing an Array or a Hash that holds itself to a `Lota::Thread::Channel`, or starting a thread with one, raises `RuntimeError` with LÖVE's message, `Cycle detected in table`. It raised `SystemStackError`, and a frozen one went into the channel and raised `SystemStackError` where it was read.
- The changelog in a release's gems, and at its tag, has the release's changes under its version and date. They were under `[Unreleased]` there.

## [0.9.1] - 2026-12-26

### Changed

- The gem's homepage, which `gem info lota` prints, is [Lota's documentation site](https://lota.setdef.com/docs/), and the gem lists the site as its documentation.

### Fixed

- A game that requires Ruby's `English` library restarts. The restart set each global the game had added to `nil`, those of `English` among them, and stopped with a `TypeError`.
- A restart sets a game's global variable to `nil` whatever letters its name has. One with a letter beyond ASCII, such as `$été`, kept its value into the next run.

## [0.9.0] - 2026-12-25

### Added

- Lota's app for Android plays a `.lota` opened from a file manager, a download, or a message, or shared to it. Opened by itself, it shows the no-game screen, which says to open or share a `.lota`. `rake android:player` builds it from a clone of Lota; no release carries it yet.
- `Lota::Graphics.set_canvas` takes `shaderlayer: true`, which draws to every layer of an array texture, or every face of a cube, at once, with the vertex shader choosing each triangle's layer by writing `gl_Layer`, in GLSL 4, as LÖVE's `shaderlayer` does. `Lota::Graphics.supported.shaderlayer` is whether the system can, and `Lota::Graphics.canvas` ends in a Hash with `shaderlayer: true` while it's on.
- Lota takes a number wherever LÖVE takes text and Lua would convert it, and text that reads as a number wherever LÖVE takes a number: `Lota::Graphics.print(42, 10, 10)` prints 42, and `Lota::Graphics.print("Score", "10", 10)` prints at 10. Both raised TypeError. A number reads as LÖVE writes it, so `10.0` is `10`.
- The event queue carries Lota's objects and `Fiddle::Pointer`s, as in `Lota::Event.push(:loaded, image)`, and in an Array or a Hash too. Pushing one raised an error. `Lota::Event.restart` takes a pointer as well.
- `Lota::Graphics.canvas=` and `set_canvas` take whatever `Lota::Graphics.canvas` returns, so a game can put back the canvases it found. They raised TypeError for canvases with a depth and stencil texture.
- `Lota::Event.quit` takes every value LÖVE's does: `Lota::Event.quit(:restart, value)` starts the game again, as `Lota::Event.restart(value)` does, and `Lota::Event.quit(0, nil, true)` ends it without calling `Lota.quit`.
- `Lota::Audio::Source#queue` takes a `Fiddle::Pointer` to samples, with an offset, a length, a sample rate, a bit depth, and a channel count, as LÖVE takes a light userdata.
- The fuser's program, given `--build`, takes `--identifier`, `--app-version`, `--icon`, `--sign`, `--sign-command`, and `--notarize`, as `lota fuse` does, and `--deb` for a Debian package on Linux, so a CI pipeline makes signed apps of a `.lota` from a release's download, with no Ruby. [The sharing guide](doc/guide/sharing.md#making-apps-in-ci) has a complete GitHub Actions job.

### Changed

- **Breaking:** On iPhone and iPad, a game that quits starts again from the beginning, as a LÖVE game does there, where it left its last frame on the screen. `Lota::Boot#call` no longer returns there, so code after it doesn't run.
- **Breaking:** On iPhone and iPad, the app no longer hides the status bar itself, as LÖVE's doesn't: it's hidden while the game's window is fullscreen or borderless. Set `t.window.fullscreen = true` to keep it hidden. A copy of the iOS host in your project keeps hiding it until you copy the host again.
- **Breaking:** The iOS kit's `hide_status_bar` is false unless you set it to true.
- **Breaking:** On iPhone and iPad, an audio session category that you choose, with the iOS kit's `audio_category` or `LotaAudioSessionCategory` in the host's `Info.plist`, holds once the game runs, where the game's start replaced it with `playback`, and it wins over `t.audio.mixwithsystem`. Both are empty unless you set them, in place of `ambient`, so a game still plays with the silent switch on, as in LÖVE. A copy of the iOS host in your project has `ambient` in its `Info.plist`, so the switch now mutes your game: empty it, or leave `audio_category: ambient` out of your kit's workflow, unless you want that. A game with `t.audio.mixwithsystem = nil` and no category now gets iOS's default, which the switch mutes.
- A frame of `Lota.run`, or of the error screen, that quits with a second value, as after `Lota::Event.quit(0, "level 2")`, returns `[status, value]`, as `love.run` returns both. It returned the status alone.
- **Breaking:** A method raises ArgumentError for an argument past the ones it reads, where many ignored it. They are the writers of several values, such as `Lota::Graphics.color = 1, 1, 1, 1, 5`; the methods that take one Array or several arguments, given an argument after the Array; and the methods that take a Transform, given an argument after it. So does `send` of a `Lota::Graphics::Shader`, given more values than the uniform has elements. To find such calls, run every part of your game: the error's backtrace names the line, and its message says how many arguments the method takes. Leave the extra ones out.
- **Breaking:** A method raises ArgumentError for an argument that only another of its forms reads, where it ignored it. A `nil` counts after a value whose type picks the form, such as a Transform in `Lota::Graphics.draw`, a Texture in `Lota::Graphics::Quad.new`, or an Array in `Lota::Math.color_to_bytes`. After a `nil` that picks the form, as in `Lota::Math::Transform.new(nil, 5)` or `Lota::Graphics.rectangle(:fill, 0, 0, 9, 9, nil, 2)`, any other value raises. So do a `hinting:`, `dpiscale:`, or `sdf:` with a font file and no size, a stream type for a `Lota::Audio::Source` that isn't streamed from a file, a second source for a `Lota::Graphics::ComputeShader`, a number after a version String in `Lota.version_compatible?`, and a slice of a 2D texture with no mipmap or rectangle after it, as in `Lota::Graphics.readback_texture(canvas, 1)` and `canvas.render_to(1)`. To find such calls, run every part of your game, as above. LÖVE never read those arguments, so leave them out, or give a font its size.
- **Breaking:** A `nil` that you write counts as an argument where LÖVE counts one. `Lota::Audio.stop(nil)` and `Lota::Audio.pause(nil)` raise TypeError, where they stopped or paused every Source. `Lota::Graphics::Font.new(nil)`, `Lota::Font::Rasterizer.new(nil, 12)`, and `Lota::Font::TrueTypeRasterizer.new(nil)` raise TypeError, where they made the default font. So do `Lota::Graphics.color_mask = true, nil, nil, nil`, two or more `nil`s given to `Lota::Graphics.stencil_state=` or `stencil_mode=`, and a `nil` area in `Lota::Keyboard.text_input=`. `Lota::Window.update_mode(nil)` changes nothing, where it raised. To find such calls, search your game for `Audio.stop(`, `Audio.pause(`, `Font.new(`, `Rasterizer.new(`, `color_mask =`, `stencil_state =`, `stencil_mode =`, and `text_input =` with a variable or a `nil` in them, and see that the variable is never `nil` there. To stop every Source, or to make the default font, call the method with no arguments.
- **Breaking:** Lota needs macOS 26 or later on a Mac, for the gem and for the apps made with it, where it needed macOS 15.
- **Breaking:** The precompiled gems are built on Ruby 4.1.0-preview2, whose ABI is `4.1.0+8`, and don't load in 4.1.0-preview1. Install 4.1.0-preview2, then install your game's gems again.
- **Breaking:** The Windows gems run on [Outfit's Ruby 4.1.0-preview2](https://github.com/outfit-rb/builds/releases/tag/v0.3.2), and no longer load in the head build of RubyInstaller they were built on. [Making a game on Windows](doc/guide/windows.md) says how to install it. Ruby then needs no MSYS2 to start or to install Lota; only a gem that compiles does. This Ruby isn't RubyInstaller's, so a game that calls `RubyInstaller::Runtime` stops with a `NameError`, and `ridk` is gone.
- **Breaking:** `lota fuse`, Lota's app, and the fuser build with Fledge 0.31.0, from 0.16.0, and the app has the Ruby Lota's gems are built on, 4.1.0-preview2 from [Outfit](https://github.com/outfit-rb/builds). An app needs macOS 26, Windows 11, or, on arm64 Linux, glibc 2.39 or newer. [Fledge's changelog](https://github.com/setdef/Fledge/blob/v0.31.0/CHANGELOG.md) lists what else changes in an app.
- **Breaking:** `lota fuse` needs a C compiler for every game, since one of the gems Fledge 0.31.0 depends on compiles. It needed one only for a game with a gem that compiles.
- **Breaking:** A phone project names its settings in `fledge.kdl`, in place of `fledge.yml`, and takes Lota's hosts from its gem: `host "ext/lota/phone/host/ios" gem="lota"`. `fledge ios project` and `fledge android project` write it, in place of `fledge build ios` and `fledge build android`. [The phone guide](doc/guide/phones.md) has the steps. If your project holds a copy of a host, copy it again: the Android host no longer loads `libfledgeext.so`, which Fledge's runtime no longer has, and the iOS host no longer has a `project.yml`.
- The iOS kit reads a game's version from its `fledge.kdl`, in place of `fledge.yml`.
- A phone build that can't download Lota's engine or extension tries again for more than four minutes before it fails, so a download server that's down for a few minutes doesn't fail the build. It gave up within a minute.
- Lota is built on LÖVE's commit `ffdd3f481`, from 2026-12-22, where it was built on `b7daef0f7`, from 2026-09-20.
- **Breaking:** Drawing to a canvas raises RuntimeError unless the pixel shader writes every canvas that is set and every component of each canvas's format, as in LÖVE, where the outputs the shader left out were undefined. To draw to several canvases at once, set a shader that writes each of them, such as with `love_Canvases[0]` and `love_Canvases[1]` in a `void effect()`.
- **Breaking:** `Lota::Keyboard.down?`, `Lota::Keyboard.scancode_down?`, and `Lota::Mouse.down?` raise ArgumentError when called with no arguments, as LÖVE does, where they returned `false`. An empty Array still returns `false`.
- `down?` and `gamepad_down?` of a `Lota::Joystick::Joystick` return `false` for an empty Array, as LÖVE does, where they raised ArgumentError.
- **Breaking:** On Windows, a game without `t.highdpi = true` is scaled by Windows on a display set above 100%, as in LÖVE, where its window kept the size in pixels it asked for. `Lota::Window.dpi_scale` is then 1.0, and the display's sizes are in the same scaled units.
- On Linux, Lota runs on SDL 3.4.22, as LÖVE does, where it ran on 3.4.10.
- On iPhone, iPad, and Android, Lota runs on SDL 3.4.22, where it ran on 3.4.10. SDL's fixes since then come with it: among them, on Android, mouse input is better, changing fullscreen style no longer waits half a second, and several rare crashes are gone. SDL's release notes list the rest.

### Removed

- **Breaking:** `lota fuse` no longer writes an AppImage on Linux, where the app comes as a `.tar.gz`. Fledge writes AppImages only for a developer who accepts the license of the LGPL component in them.
- **Breaking:** `Lota::Fuser.fledge_yml` and `Lota::Fuser::MKSQUASHFS` are gone, since the fuser writes a `fledge.kdl`, and `Lota::Fuser.new` no longer takes `env:`.

### Fixed

- A `nil` where LÖVE reads a table of settings or nothing does what leaving it out does, as in `Lota::Graphics::Image.new(data, nil)`, `Lota::Window.set_mode(800, 600, nil)`, `Lota::Window.update_mode(800, 600, nil)`, a Source's `set_filter(nil)`, and `Lota::Graphics::Video.new(file, nil)`. So does a `nil` after the four numbers of `quad.viewport = 0, 0, 16, 16, nil`. They raised ArgumentError. And a `nil` after the value in `sound.sample = 0, 0.5, nil` leaves 0.5 the sample, where it raised TypeError.
- A `nil` where LÖVE has a default for a number gets that default, as in `Lota::Physics::World.new(nil, 9.81 * 64)`, `Lota::Physics::Body.new(world, nil, nil)`, `Lota::Graphics.scale(2, nil)`, and `curve.render(nil)`. So do the same arguments of `Lota::Audio::QueueableSource.new`, `Lota::Data#string`, `Lota::Event.pump`, `Lota::System.vibrate`, a File's `set_buffer`, `Lota::Physics.new_rectangle_body`, the constructors of a PulleyJoint and a GearJoint, an ImageData's `paste`, a BezierCurve's `insert_control_point`, `rotate`, `scale`, and `render_segment`, and a SoundData's `copy_from` and `slice`. They raised TypeError.
- A Shape made with a `nil` for its Body raises TypeError, as LÖVE refuses it. It raised NoMethodError.
- The API reference, in `ri` too, has `Lota::Thread.channel`, most of `Lota::Graphics`'s methods, such as `circle`, `draw`, and `print`, and the methods of `Lota::Graphics::Texture` and `Lota::Graphics::GraphicsBuffer`. It left them out.
- A line or polygon outline with a sharp corner between short segments no longer has a spike far outside the line, and a point repeated in a line no longer breaks its bevel joins.
- A game on Vulkan no longer waits for the GPU each time a Buffer, Mesh, or other object with a buffer is freed.
- A game on Vulkan goes on when the system won't give it a surface to draw to, and draws again once it will, where it raised an error.
- `Lota::Graphics::ComputeShader.new` no longer leaks memory each time it's called.
- Making a `Lota::Graphics::Video`, or setting what a video keeps time by with `source=` or `sync=`, no longer crashes the game now and then.
- Two threads that call the same method at once each keep the text they passed, such as a channel's name or a file's. One could get the other's, so a thread that asked for one channel took messages from another, ended early, or waited forever, and `Lota::Thread::Thread#error` was `nil`.

## [0.8.0] - 2026-11-21

### Added

- `lota path/to/file.rb` runs that Ruby file in the place of `main.rb`, from its folder, as `love path/to/file.lua` does, and `lota` takes a game given as a `file://` URI.
- `lota` reads LÖVE's options `--fused`, `--console`, `--game PATH`, `--renderers LIST`, and `--excluderenderers LIST` anywhere among its arguments, as `love` does, and gives the game its arguments without them; `--renderers` and `--excluderenderers` win over `conf.rb`'s, and `--console` changes nothing yet.
- The fuser, an app that makes a `.lota` opened with it, or given to its program after `--build`, into an app of its own, with no Ruby on the computer, through Fledge's `fledge build --from` (`Lota::Fuser`); `rake "fuser[GEM]"` builds it from a clone of Lota.
- Each release also publishes Lota's extension prebuilt for each iOS slice and Android ABI beside the engines, as `lota-extension-ios-arm64.tar.gz` and the like, built against them and the phone Ruby of the Fledge `lota fuse` builds with, and pinned beside them. A phone build from the release's source gem links it and compiles only its three-line entry point, so it needs neither Rice nor CMake. A gem whose files differ from the extension's compiles the extension, and a phone Ruby of another ABI stops the build, saying to name the Fledge the extension was built with or to pass `--with-rice-dir`, with which the build compiles the extension for that Ruby.
- Each release also publishes, for each desktop, Lota's app, which plays a `.lota` opened with it or dropped on its "no game" screen as LÖVE's app plays a `.love`, and the fuser, which makes a `.lota` into an app of its own; each as an archive and an installer, such as `Lota-arm64-darwin.dmg` and `Lota.Fuser-x64-mingw-ucrt-setup.exe`, carrying the release's version and listed in its `SHA256SUMS`, so neither a player nor a developer needs a clone of Lota to have them

### Changed

- `lota fuse` builds with Fledge 0.16.0, was 0.14.0; Fledge's changelog says what changes in an app.
- A fused Linux app is about 69 MB smaller unpacked, since Fledge 0.16.0's runtime carries its static libruby without debug information.
- An Android app built as the phone guide says carries the NDK's shared C++ runtime, `libc++_shared.so`, about 1.4 MB in each ABI, with its licence in `notices/libc++_shared.txt`, and Lota's extension links it, where it linked a static copy of its own.
- **Breaking:** `Lota::Event.restart` runs the game again in its process on every platform, as LÖVE's restart does, where it replaced the process with `exec`: a game on iPhone, iPad, or Android restarts where it ended, a game in the macOS App Sandbox restarts where macOS 15 killed it, `Lota::Boot#call` runs the game again where it returned, and on Windows the process keeps its id. What a game changed outside its own files, such as a built-in class or a gem it loaded, stays from one run to the next.
- **Breaking:** `Lota::Boot#restart?` and `Lota::Boot#restart_value` are gone: `Lota::Boot#call` now returns only once the game quits, so there is no restart for them to report.
- **Breaking:** `lota path/to/game` runs a game, as `love path/to/game` does, and `lota run` is gone. `lota` alone prints its usage and shows the no-game screen, where it printed its usage, so the game in the current folder runs with `lota .`, and `-v` and `-h` are gone, as `love` has only `--version` and `--help`, which print LÖVE's usage with Lota's names.
- **Breaking:** `Lota::Boot.new(nil, arguments)` takes the game from its arguments, as the `lota` program does, where `nil` named the current folder; given a folder, it reads LÖVE's options among the arguments and leaves them out of the game's.
- `lota` given a path that holds no game, or a file that is not a `.lota`, prints its usage and opens a window that shows the error, as `love` does with a path it cannot load, where it printed the error and exited before opening one.

### Fixed

- `Lota.filedropped` receives the file dropped on the window, or opened with a fused app on macOS, as a `Lota::Filesystem::File`, as LÖVE's `love.filedropped` does, where handling the event raised RuntimeError.

## [0.7.1] - 2026-11-21

### Added

- Each release publishes LÖVE's engine prebuilt for each iOS slice and Android ABI beside its gems, as `lota-engine-ios-arm64.tar.gz`, `lota-engine-ios-arm64-simulator.tar.gz`, `lota-engine-android-arm64-v8a.tar.gz`, and `lota-engine-android-x86_64.tar.gz`, with their checksums in its `SHA256SUMS`. A phone build fetches them without `--with-lota-source`: from the release's source gem, `lota-VERSION.gem`, which each release now also publishes and which pins that release's engines in `ext/lota/phone/engines.txt`, or from a clone of trunk, where CI pins the newest release's after each release.

## [0.7.0] - 2026-11-21

### Fixed

- `Lota::Font::TrueTypeRasterizer.new`, `Lota::Font::Rasterizer.new`, and `Lota::Graphics::Font.new` check the hinting mode before the DPI scale and the font, as LÖVE does, where a font file that could not be read, or a DPI scale of the wrong kind, raised first; `Lota::Graphics::Font.new` given a font and no size ignores the settings, as LÖVE does, where it raised TypeError for one of the wrong kind.
- `Lota::Filesystem.mount_full_path` and `.mount_common_path` read an `append` that is not `true` or `false` as `false`, as LÖVE does, where they took its truthiness.
- `Lota::Filesystem.mount` mounts a `File` that `open_native_file` opened or `Lota.filedropped` received, by its filename, as LÖVE means to, and reads an `append` that is not `true` or `false` as `false`, as LÖVE does, where it raised; `mount` and `unmount` raise `TypeError` for any other `archive` that is neither a `String` nor a `Lota::Data`, where they raised `NoMethodError`.
- **Breaking:** Every setter LÖVE reads with `luax_checkboolean` raises TypeError for a value that is not `true` or `false`, `nil` included, as LÖVE does, where it took any value's truthiness: `Lota::Mouse.visible=`, `grabbed=`, and `set_relative_mode`; `Lota::Keyboard.key_repeat=` and `text_input=`; `Lota::Joystick.background_events=` and `Joystick#sensor_enabled=`; `Lota::Window.set_fullscreen` and `display_sleep_enabled=`; `Lota::Graphics.color_mask=`, `depth_mode=`, which checks the flag before the compare mode, and `wireframe=`; `Lota::Audio.set_output_spatialization`, `set_mix_with_system` (and so `t.audio.mixwithsystem`), and `Source#looping=` and `#relative=`; `Lota::Filesystem.symlinks_enabled=`; and `Lota::Physics::Body#active=`, `awake=`, `bullet=`, `fixed_rotation=`, and `sleeping_allowed=`, `Shape#sensor=`, `World#sleeping_allowed=`, `Contact#enabled=`, and the `motor_enabled=` and `limits_enabled=` of `RevoluteJoint`, `PrismaticJoint`, and `WheelJoint`.
- `Lota::Physics::World.new` lets Bodies sleep when given `nil` for `sleep`, as LÖVE does, where it took `nil` as `false`.
- `Lota::Filesystem.identity=` and `t.appendidentity` read an `append` that is not `true` or `false` as `false`, as LÖVE does, where they took its truthiness.
- `Lota::Physics::Body#apply_torque` and `#apply_angular_impulse` take whether to wake the Body after the amount, as LÖVE's `applyTorque` and `applyAngularImpulse` do, where they raised ArgumentError for it.
- `Lota::Video::VideoStream#sync=` given something it cannot keep time by says what it expected in LÖVE's words, "Source or VideoStream or nil", where it listed them with commas.
- `Lota::Filesystem.lines` given something other than a String raises TypeError saying it "expected filename.", as LÖVE does, where it raised the binding's own message.

## [0.6.0] - 2026-11-21

### Fixed

- `Lota::Graphics.draw` and `.draw_layer` given `nil` in place of the quad, then a `Lota::Math::Transform`, report the missing quad, as LÖVE does, where they reported the Transform.
- `Lota::Graphics::Buffer.new` and `Lota::Graphics::Mesh.new` with a format of its own report an unknown usage, or mesh mode, before a fault in the format, as LÖVE does.
- `Lota::Graphics::TextBatch#setf` checks its wrap limit and alignment before its text, as LÖVE does.
- `Lota::Graphics::Buffer.new` raises TypeError for a `usage` or `debugname` that is not a name or text, before reading the format, as LÖVE does, where it read them as text after the format.
- `Lota::Graphics.draw_from_shader` raises TypeError for a `nil` count, where it drew nothing, and `.draw_from_shader_indirect` given a primitive checks its name before its buffer, as LÖVE does.
- `Lota::Graphics::Mesh.new` raises TypeError for a usage that is not a name, where it ignored one in the standard form, checks the mode and usage before the vertex format, and raises TypeError for an older format entry whose name or type is `nil` or a boolean, as LÖVE does.
- `Lota::Graphics::Mesh#set_vertex_map` given a Data and no index type, or `nil`, raises TypeError, as LÖVE does, where it raised IndexError or an unknown-type error.
- `Lota::Graphics.readback_texture` and `.readback_texture_async` raise TypeError for a texture that is not a `Lota::Graphics::Texture`, before checking the other arguments, as LÖVE does, where they raised NoMethodError.
- `Lota::Graphics::TextBatch#add` and `#addf` raise TypeError for a placement value that is not a number, as LÖVE does, where they dropped it and read the numbers after it in its place.
- `Lota::Graphics.clear(nil)` clears to transparent black, and `Lota::Graphics.scissor =` four `nil`s or an empty Array stops clipping, as LÖVE does, where they raised.
- `Lota::Graphics.set_canvas(depthstencil: target)` with no canvases draws to that target alone, and `Lota::Graphics.canvas` is then empty, as LÖVE does, where it drew to the window again.
- `Lota::Graphics::Texture#replace_pixels` takes a `Lota::Image::CompressedImageData`, and the mipmap of it to copy as a new last argument, as LÖVE does, where it raised TypeError.
- `Lota::Graphics::SpriteBatch#add`, `#set`, `#add_layer`, and `#layer=` take a `Lota::Math::Transform` in place of the numbers, after the quad when there is one, as LÖVE does, where they raised TypeError.
- `Lota::Joystick.save_gamepad_mappings` with a file name raises the message of a write that fails, as LÖVE does, where it returned the mappings as if it had written them.
- `Lota::Mouse.down?` takes its buttons as one Array, as LÖVE's `isDown` takes a table, where it raised TypeError.
- `Lota::Event.push` raises TypeError for a name that is neither a Symbol nor a String before it reads the arguments, as LÖVE does, where it queued the name's `to_s`.
- `Lota::Sensor.enabled=` raises TypeError when whether the sensor is on is not `true` or `false`, as LÖVE does, where it took any value's truthiness.
- `Lota::Audio::Source#set_effect` raises TypeError for an on-or-off value that is not `true`, `false`, or `nil`, as LÖVE does, where it set the effect.
- `Lota::Window.set_mode` and `update_mode` raise TypeError for an `x` or `y` that is not a number, as LÖVE does, where a String became 0 and other values raised NoMethodError.
- `Lota::Audio::RecordingDevice#start` raises TypeError for samples given as `nil`, as LÖVE does, where it recorded with the device's last settings and dropped the rest.
- `Lota::Audio::Source#queue` raises TypeError for something other than a SoundData, and for an offset or length given as `nil` or as anything but a number, as LÖVE does, where it raised NoMethodError or queued every sample.
- `Lota::Data::ByteData#string=` takes a `nil` offset as 0, as LÖVE does, where it raised.
- `Lota::Mouse::Cursor.new` takes a `nil` hot spot as 0, as LÖVE does, where it raised.
- **Breaking:** `Lota::Math::RandomGenerator.new(nil)` raises TypeError, as LÖVE's `newRandomGenerator(nil)` does, where it made a generator from the usual seed; leave the seed out for that.
- **Breaking:** `Lota::Window.show_message_box` with an empty Array of buttons raises RuntimeError, as Lota raises every error LÖVE raises with `luaL_error`, where it raised ArgumentError.
- `Lota::Filesystem.write`, `append`, and `File#write` given a negative size return `nil` and LÖVE's message, `"Invalid write size."`, as LÖVE does, where they wrote nothing and returned `true`.
- **Breaking:** `Lota::Math::Transform#matrix=` and `Lota::Graphics.projection=` check the layout before the elements, and raise TypeError for fewer than sixteen elements, as LÖVE does, where they raised ArgumentError for the count first.
- **Breaking:** `Lota::Image::ImageData#map_pixel` checks the rectangle's numbers before the block, and raises RuntimeError with LÖVE's message for one that is not a number, as LÖVE does, where it raised TypeError, and checked the block first.
- `Lota::Image::ImageData.new` with a size checks the size and the format before the kind of its bytes, as LÖVE does, where bytes of the wrong kind raised first.
- `t.externalstorage = true` puts an Android game's save directory on the app's external storage, as in LÖVE. Lota kept the setting but never passed it to the engine, so the game saved on internal storage.
- `Lota::Sound::SoundData.new(file, buffer_size, type)` decodes the file with that buffer size and stream type, and raises `ArgumentError` for a stream type LÖVE does not know, as `love.sound.newSoundData` does; it ignored both. A sample rate, bit depth, or channel count given as `nil` takes its default, as in LÖVE, where it raised `TypeError`.
- `Lota::Filesystem.write` and `append` take any `Lota::Data`, such as a `ByteData`, as LÖVE does, where they took only a `FileData`.
- Every texture constructor (`Texture.new`, `Image.new`, `ArrayTexture.new`, `CubeTexture.new`, `VolumeTexture.new` and their `Image` kin), `Lota::Graphics::Font.new`, `Lota::Graphics::ImageFont.new`, `Lota::Graphics::Shader.new`, `ComputeShader.new`, and `Lota::Graphics.validate_shader` take a `Lota::Filesystem::File` where LÖVE does, and `Font.new` takes any `Lota::Data` holding a TrueType font with a size, as LÖVE does.
- `Lota::Sound::Decoder.new` and `Lota::Audio::Source.new` take a `Lota::Filesystem::File`, decoding from the `File` itself or with `:memory` from what it reads, and any `Lota::Data`, as LÖVE does, where they took only a file name or a `FileData`; `Decoder.new` takes a `nil` buffer size as the default.
- `Lota::Graphics::ComputeShader.new` takes a second source, as LÖVE's `newComputeShader` does, which it reads and looks up as `Shader.new` reads its second and compiles only when the first is `nil`.
- A `File` that cannot be read raises `RuntimeError` with LÖVE's message in `Lota::Font`'s rasterizers, where it raised `TypeError`; `ImageFont.new` checks its image before its spacing and DPI scale, as LÖVE does; and `Shader.new` passes over a source argument that is neither a `String` nor a file, as LÖVE does, where it raised.
- `Lota::Filesystem.mount` mounts a `File` that `open_native_file` opened, by its filename, as LÖVE does, and reads an `append` that is not `true` or `false` as `false`, as LÖVE does, where it raised; `mount` and `unmount` raise `TypeError` for any other `archive` that is neither a `String` nor a `Lota::Data`, where they raised `NoMethodError`.
- **Breaking:** `Lota::Physics::CircleShape.new`, `RectangleShape.new`, and `EdgeShape.new` check a destroyed Body before they count the numbers after it, as LÖVE does. `EdgeShape.new` makes a lone edge when its fifth number is `nil`, and raises TypeError for a missing number, where it raised ArgumentError for fewer than four and IndexError for five to seven.
- `Lota::Physics::Shape#ray_cast` chooses its form as LÖVE does, casting where the Body is unless the seventh argument is given and not `nil`, and takes a `nil` child as 1; a `nil` among the extra arguments raised TypeError.
- **Breaking:** `Lota::Physics::RevoluteJoint.new`, `WeldJoint.new`, and `PrismaticJoint.new` raise TypeError for an explicit `nil` reference angle, as LÖVE does, where they left the angle out; `FrictionJoint.new` and `WheelJoint.new` no longer read a value after `collide_connected`, as LÖVE does not.
- An explicit `nil` takes the default, as LÖVE's optional numbers do, for `Lota::Physics::RectangleShape.new`'s angle, `Lota::Physics::Fixture.new`'s density, and the child of `Lota::Physics::Shape#compute_aabb` and `#bounding_box`; each raised TypeError.
- **Breaking:** `Lota::Physics::ChainShape.new` and `Lota::Physics.new_chain_body` raise TypeError for a `loop` that is not `true` or `false`, as LÖVE does; they took `nil` as `false` and anything else as `true`.
- **Breaking:** `Lota::Physics::Body#world_points` and `#local_points` return an odd value left over first, as it was given, then the transformed pairs, as LÖVE does; they returned it last, as a Float. Given fewer than two values, they raise LÖVE's message, "Incorrect number of arguments. Got [1], expected at least [2]".

## [0.5.5] - 2026-11-20

### Changed

- `lota fuse` builds with Fledge 0.14.0, was 0.13.0; Fledge's changelog says what changes in an app.
- `lota fuse` judges a Gemfile's `ruby` line by the Ruby of Fledge's runtime as RubyGems names it, `4.1.0.preview1` on macOS and Linux and `4.1.0.dev` on Windows, where it judged plain `4.1.0`: a line that asks for `4.1.0-preview1` exactly now fuses on macOS and Linux, though not on Windows, and a range whose first bound is a preview, such as `ruby ">= 4.1.0.a", "< 4.2"`, now fuses under Bundler 4.0.
- When the lockfile has no checksum for its Bundler, the advice `lota fuse` passes on from Fledge is to run `gem install bundler -v VERSION`, then `bundle lock --add-checksums`, where it was `bundle install`, which wrote no checksum for a Ruby's own Bundler.
- An Android app carries Lota's engine and extension as a library of their own, `libfledgeext.lota.native.so`, which Ruby loads on its own thread when the game requires Lota, where Fledge linked them into `libfledgeext.so`, which the host loaded before Ruby started; `rake android:notices` names the new file.

## [0.5.4] - 2026-11-19

### Added

- `lota fuse` reads Bundler's `with` and `without` settings as Bundler reads them for the game's folder (its `.bundle/config`, `BUNDLE_WITH` and `BUNDLE_WITHOUT`, then your own), where it read only your own: a group in `with`, such as `bundle config set --local with development`, ships in the app, which still leaves out the `development` and `test` groups by default.

### Changed

- `lota fuse` builds with Fledge 0.13.0, was 0.12.0; Fledge's changelog says what changes in an app.

### Fixed

- `lota fuse` builds a game with the Bundler that `bundle` runs in the game's folder, wherever you run it from. It took the Bundler that the lockfile in the folder it ran from, or in a folder above it, named, so one game could be locked by another Bundler, or refused by Fledge, depending on that folder.
- On Ruby 4.1, reading four or more values at once (`Lota::Graphics.color`, `background_color`, `scissor`, `Lota::Image::ImageData#pixel`, `Lota::Math::Transform#matrix`, `Lota::Graphics::Mesh#vertex`, a ray cast's hit, a shape's points, and the like), polling a message of four or more values such as a mouse move's, and a physics callback's four or more arguments no longer set off major garbage collections: each such Array now holds its values inline, with no buffer from malloc, which Ruby 4.1 counts toward an `oldmalloc` major collection. A frame that read the color 1,000 times ran 17 of them in 10,000 frames, and now runs none.
- `Lota::Graphics.color=`, `Lota::Graphics.background_color=`, and `Lota::Graphics::SpriteBatch#color=` allocate only the Array their values arrive in, as in 0.3.1; since 0.4.0 each call allocated a second.
- A phone app built from a clone of Lota at a release's tag, by the iOS kit or by hand, has that release's `Lota::VERSION`, where it had `0.0.1.dev`: `rake phone:gem`, which lays out the folder a phone project names as its `lota` gem, stamps it in.

## [0.5.3] - 2026-11-15

### Changed

- `lota fuse` stops before it writes anything when an `--exclude` pattern would leave out the file the game's Gemfile reads its Ruby version from (`ruby file: ".ruby-version"`), or its folder, as it stops for `conf.rb` and `main.rb`, where Bundler stopped later, as it locked the project's gems.

## [0.5.2] - 2026-11-14

### Added

- `lota run game.lota` plays a game in one file, its folder zipped, as `love game.love` plays a `.love`: `Lota::Filesystem` reads the archive, which is its `source`, and the game saves under the archive's name, while its Ruby runs from a copy unpacked once into the system's cache folder, so `require`, `require_relative`, `__dir__`, and `File` work as from the folder, in a `Lota::Thread::Thread` of one of its files too. An archive with an entry that would land outside the folder, match another but for case, take a name Windows forbids, hold native code, be a symbolic link, or, on Windows without long paths, need a path longer than 259 characters, is refused, naming the entry.

## [0.5.1] - 2026-11-14

### Fixed

- A `Lota::Thread::Thread` made from a file runs its code under the file's real path, so `__FILE__`, `__dir__`, `require_relative`, and backtraces name the file, as LÖVE names a thread's chunk for its file, where they named the file as the game knows it, relative to the working directory.

## [0.5.0] - 2026-11-13

### Added

- Deprecation notices are drawn over the frame, as LÖVE draws them: the newest four, in a dark band at the bottom of the window, for 20 seconds after the latest, while `Lota.deprecation_output?` is true.
- `love.thread`: `Lota::Thread`, which boot opens unless `t.modules.thread` is false, and `lota.thread`; `Lota::Thread.channel`; `Lota::Thread::Channel` (`new`, `push`, `supply`, `pop`, `demand`, `peek`, `count`, `read?`, `clear`, `perform_atomic`), which carries any of Lota's objects as itself and hands back a fresh copy of each message, its Strings, Arrays, and Hashes unfrozen; and `Lota::Thread::Thread` (`new`, `start`, `wait`, `error`, `running?`), whose code runs in a Ractor of its own. `lota.graphics` and `lota.window` are `nil` in a thread's code, as in LÖVE, and the user data and World callbacks one thread sets raise `Ractor::IsolationError` in another.
- `Lota::Graphics.capture_screenshot` takes a `Lota::Thread::Channel`, which gets the frame as an `ImageData` once it is presented, as `love.graphics.captureScreenshot` takes a Channel.
- `Lota.threaderror(thread, error)`, called when a thread's code raises; its default raises the error in the game, as `love.threaderror` does.
- A Ractor other than the main one may call Lota's modules, holding wrappers of its own for the engine objects it reads, but `Lota::Graphics` and `Lota::Window` raise `ThreadError` there, as on any thread but the main one.
- `Lota::Window.show_file_dialog`, translating `love.window.showFileDialog`: it shows the system's dialog for opening files, opening a folder, or saving, and calls its block or callable with the chosen paths, the chosen filter's name, and any error when the event queue is next pumped after the player chooses.
- `Lota::Graphics.clear` takes an Array of components for each canvas being drawn to, as `love.graphics.clear` takes a table for each, with an empty Array or `nil` leaving a canvas as it is.
- A phone build fetches LÖVE's engine and its libraries prebuilt for its iOS slice or Android ABI from the release that `ext/lota/phone/engines.txt` names, checked against the SHA-256 it pins, unless `bundle config build.lota` passes `--with-lota-source`, which builds them from source as before; `--with-lota-engine-url` names a mirror and `--with-lota-engine-cache` the folder they are kept in.

### Changed

- **Breaking:** A `Lota::Data` is no longer `Ractor.shareable?`: each Ractor holds its own wrapper of an engine object, as each of LÖVE's Lua states holds its own userdata, so a release in one ends only that one's use. Pass a Data, or any of Lota's objects, to another Ractor through a `Lota::Thread::Channel` or a thread's arguments, which carry it as itself.
- **Breaking:** Requires Ruby 4.1 (preview or later); Ruby 4.0 is no longer supported. Each precompiled gem accepts Ruby 4.1's previews and releases, and the Windows gems are built on the head build of RubyInstaller that Fledge keeps, since RubyInstaller publishes no 4.1 preview; another day's head build need not load them.
- `lota fuse` builds with Fledge 0.12.0, whose runtimes are Ruby 4.1, was 0.10.0.
- Lota's loop allocates fewer objects calling a game's callbacks: two a call, the arguments and the callback's `Method`, where it allocated five to seven, so a game with an empty `update(dt)` and `draw` costs 7 objects a frame instead of 14.
- `Lota::VERSION` is a release's version only in that release's gems; a clone of the repository, and a gem built from one, is `0.0.1.dev`, which sorts before every release.

### Fixed

- An object a game releases while another thread's call still uses it is let go as that call ends, rather than when Ruby collects its wrapper.
- A game that releases an object and still holds it no longer stops Ruby at the next garbage collection with "[BUG] object allocation during garbage collection phase".
- On 64-bit Android, a new engine object, such as a `SoundData` or a `Shader`, no longer comes back as an older object of the same class or another that lay close by in memory, which released the new object and made `SoundData#sample=` raise "Attempt to set out-of-range sample!" and `Shader#send` "Shader uniform ... does not exist." on most launches.
- `t.gammacorrect` in `Lota.conf` prints LÖVE's deprecation notice, replaced by `t.graphics.gammacorrect`, as `love.conf`'s does.

## [0.4.0] - 2026-11-12

### Added

- On iOS and iPadOS, `Lota::Sound::SoundData.new`, `Lota::Sound::Decoder.new`, and `Lota::Audio::Source.new` read AIFF and AAC (`.m4a`) files through Core Audio, as LÖVE's iOS build does.
- `require: lota/rubocop` in a game's `.rubocop.yml` adds `Lota/RuleFourCondition`, a RuboCop cop that flags a module function that returns several values, such as `Lota::Mouse.position`, used directly as a condition.
- `Lota::Image::ImageData.new` decodes a `Lota::Filesystem::File` or any `Lota::Data`, as `love.image.newImageData` does, and raises `TypeError` for anything else.
- `Lota::Image.new_cube_faces`, returning the six `ImageData` of a cube map in one image, translating `love.image.newCubeFaces`.
- `Lota::Graphics.points` takes an Array of points, each an Array of its x, y, and optionally red, green, blue, and alpha, as `love.graphics.points` takes a table of tables.
- `Lota::Audio.play`, `stop`, and `pause` take several Sources, or an Array of them, as `love.audio.play`, `stop`, and `pause` take several or a table.
- `Lota::Graphics.readback_buffer`, `readback_buffer_async`, `copy_buffer`, `copy_buffer_to_texture`, `copy_texture_to_buffer`, `draw_from_shader`, and `draw_from_shader_indirect`, and `Lota::Graphics::SpriteBatch#attach_attribute`, translating the LÖVE 12 functions of those names.
- `Lota::Physics.new_circle_body`, `new_rectangle_body`, `new_polygon_body`, `new_edge_body`, and `new_chain_body`, each returning a new Body and its Shape.
- LÖVE's deprecated forms of `Lota::Physics::CircleShape.new`, `RectangleShape.new`, `PolygonShape.new`, `EdgeShape.new`, and `ChainShape.new` without a Body, and the deprecated `Lota::Physics::Fixture.new`, which attaches a copy of such a Shape to a Body; `Fixture ===` is true of every Shape.
- `Lota::Data#pointer`, `Lota::Data#ffi_pointer`, and `Lota::Window.pointer`, each a `Fiddle::Pointer` to the address LÖVE gives Lua, the Data's sized as the Data is; they need `gem "fiddle"` in the game's Gemfile, which Lota does not depend on.
- `Lota::Mouse.global_position`, `Lota::Sound::Decoder#seek`, and `Lota::Filesystem.open_native_file`, matching `love.mouse.getGlobalPosition`, `Decoder:seek`, and `love.filesystem.openNativeFile`; `global_position` leaks no memory and places the pointer on its own display, where LÖVE leaks on every call and misplaces it on a third display or after one away from the desktop's origin.
- `Lota::Filesystem.load(name, mode = nil)`, matching `love.filesystem.load`: reads a file of Ruby through LÖVE's filesystem, raises `SyntaxError` at once for code that does not compile, and returns `[proc]`, whose call runs the code at the top level with its arguments as `ARGV`, or `[nil, message]` for a file it cannot read; mode `:b` loads, and `:t` refuses, Ruby's compiled instruction sequences (`RubyVM::InstructionSequence#to_binary`) as LuaJIT's bytecode is binary, and `:b` refuses Ruby source, which is text.
- `Lota::Filesystem::File#open` takes a block: when the file opens, it yields the file, closes it afterward, and returns the block's value; otherwise it returns what `open` returns without a block.
- `Lota::Graphics.stencil_mode=` and `stencil_mode`, `blend_state=` and `blend_state`, `default_mipmap_filter=` and `default_mipmap_filter`, `low_power_preferred?`, and `discard`, translating LÖVE 12's `setStencilMode`, `getStencilMode`, `setBlendState`, `getBlendState`, `setDefaultMipmapFilter`, `getDefaultMipmapFilter`, `isLowPowerPreferred`, and `discard`.
- `Lota::Graphics.clear` takes `false` or `true` in place of the color, and the stencil and depth to clear to, or `false` to leave them, after it.
- `Lota::Graphics.readback_texture_async`, returning a `Lota::Graphics::GraphicsReadback` (`complete?`, `error?`, `wait`, `update`, `buffer_data`, `image_data`).
- `Lota::Graphics::Texture#view_formats`, and `Lota::Graphics::SpriteBatch#add_layer` and `layer=`, translating `SpriteBatch:addLayer` and `setLayer`.
- `Lota::Graphics::CubeTexture.new`, `ArrayTexture.new`, and `VolumeTexture.new`, translating LÖVE 12's `newCubeTexture`, `newArrayTexture`, and `newVolumeTexture`, each returning a `Texture` and matching with `===` a texture of its type; `CubeImage.new` and its kin call them.
- `Lota::Graphics::TextureView.new`, translating `love.graphics.newTextureView` with its settings as keywords and returning a `Texture`; `TextureView === x` is true of every `Texture`.
- `love.video`: `Lota::Video`, which boot opens unless `t.modules.video` is false, and `lota.video`; `Lota::Video::VideoStream` (`new`, `sync=`, `filename`, `play`, `pause`, `seek`, `rewind`, `tell`, `playing?`).
- `Lota::Graphics::Video` (`new` with `audio:` and `dpiscale:`, `stream`, `source`, `source=`, `width`, `height`, `dimensions`, `pixel_width`, `pixel_height`, `pixel_dimensions`, `filter`, `filter=`, `play`, `pause`, `seek`, `rewind`, `tell`, `playing?`), which `Lota::Graphics.draw` draws.
- The gem carries libtheora, which plays Ogg Theora video, under its BSD-3-Clause license, and the notices name it.
- `Lota::Filesystem.new_file_data`, translating `love.filesystem.newFileData` in all its forms, which copies a String or a `Lota::Data` under a name or reads a file name, a `File`, or a `FileData`, and `Lota::Filesystem.new_file`, translating the deprecated `love.filesystem.newFile`; each returns an Array of its object, or of `nil` and LÖVE's message.
- `Lota::Filesystem.read(:data, filename, size = nil)` reads into a `Lota::Filesystem::FileData`, with the container first as `love.filesystem.read` takes it.

### Changed

- **Breaking:** `Lota::Filesystem::FileData.new(contents, name)` is gone, replaced by `Lota::Filesystem.new_file_data(contents, name)`, which returns `[file_data]`: `newFileData` can return `nil` and a message, so rule 17 makes it a module function.

### Changed

- The Windows gems carry SDL as `SDL3.dll` beside `OpenAL32.dll`, as LÖVE's Windows build ships it, where they linked it into the extension, and load it from the gem's own directory.
- Every `Lota::Data`, such as a `ByteData`, `FileData`, `ImageData`, or `SoundData`, is frozen, and Ractors can share it: `Ractor.shareable?(data)` is true.
- `Lota::Timer.sleep` lets Ruby's other threads, and its garbage collector, run while it sleeps.

### Deprecated

- `Lota::Graphics.canvas_formats` and `image_formats`, returning a frozen `Lota::Graphics::CanvasFormats` and `ImageFormats`; `set_new_font`; `Lota::Graphics::Texture#new_image_data`; and `stencil`, `stencil_test=`, and `stencil_test`, translating the functions LÖVE 12 deprecates, each printing LÖVE's notice the first time it is called.

### Fixed

- Lota builds from a clone of its repository with GCC 13 and 15, as on Ubuntu 24.04 and 26.04, where warnings inside Ruby's, Rice's, and libstdc++'s headers stopped the build, the sanitized one included, and the libmodplug it builds no longer needs glibc's `libmvec`.
- Two threads that call `Lota::Data#perform_atomic` on one Data take turns, where the second stopped both for good: it waits for the first without holding Ruby's GVL. `perform_atomic` keeps out other `perform_atomic` calls, as LÖVE's does, and no longer holds the Data's own mutex while its block runs.
- `Lota::Audio.recording_devices` returns an empty list when nothing can record, where LÖVE lists one device named `""` that cannot start.
- A finger the system cancels, as iOS does when a gesture takes it, now calls `touchreleased` in order with the other events and leaves `Lota::Touch.touches`; in LÖVE it never ends.
- On Windows, an engine object Lota hands back again, such as the Shader in use or a Shape a contact names, is the same Ruby object each time, as on macOS and Linux, where it was a new one each time.
- On Vulkan, `Lota::Graphics.present` no longer raises `IndexError` ("vector") when a rebuilt swap chain has more images than the first, as on Android with vsync off; LÖVE's `vulkan/Graphics.cpp` is now compiled with Lota's patch `ext/lota/engine/vulkan_semaphores.patch` on Linux, Windows, and Android.
- On Vulkan, a present that fails before its frame reaches the GPU leaves the error screen able to draw, where it crashed; LÖVE's `vulkan/Graphics.cpp` is also compiled with Lota's patch `ext/lota/engine/vulkan_submit.patch`.
- A game whose audio device goes away, as when headphones are unplugged, keeps running: Lota calls `Lota.audiodisconnected(sources)` with the Sources that stopped and, unless it returns a truthy value, moves playback to the system's default device, as LÖVE does; before, the event raised an error.
- `Lota::Graphics.color=` reads an Array as `love.graphics.setColor` reads a table: its first four elements, ignoring any after them, and `TypeError` with LÖVE's message, not `ArgumentError`, when red, green, or blue is missing or not a number.
- `Lota::Graphics.background_color=` reads an Array as `love.graphics.setBackgroundColor` reads a table, as `color=` does: its first four elements, and `TypeError` with LÖVE's message, not `ArgumentError`, when red, green, or blue is missing or not a number.
- `Lota::Graphics::SpriteBatch#color=` reads an Array as `SpriteBatch:setColor` reads a table, as `color=` does: its first four elements, and `TypeError` with LÖVE's message, not `ArgumentError`, when red, green, or blue is missing or not a number.
- A color in colored text, as `Lota::Graphics.print` and `TextBatch#add` take it, is read as `luax_checkcoloredstring` reads a table: `TypeError` with LÖVE's message, not `IndexError`, when red, green, or blue is missing or not a number, and elements after the fourth are ignored.

## [0.3.1] - 2026-11-09

### Added

- `lota fuse --sign-command COMMAND` and `--notarize PROFILE` pass Fledge's options of the same names, signing a Windows app with a command of your own and having Apple notarize a signed macOS app, and `Lota::Fuse::Options#sign_command` and `#notarize` hold them.
- `love.image`'s compressed images: `Lota::Image::CompressedData.new` reads a DDS, KTX, PVR, PKM, or ASTC file into a `Lota::Image::CompressedImageData` (`clone`, `width`, `height`, `dimensions`, `mipmap_count`, `format`, `linear=`, `linear?`), and `Lota::Image.compressed?` asks whether it can; `Lota::Graphics::Texture.new` and `Image.new` also take a CompressedImageData.

### Changed

- `lota fuse` builds with Fledge 0.10.0, was 0.9.0.

### Fixed

- On iOS 27 and iPadOS 27, a game launched in landscape gets a landscape window, where SDL gave it a portrait one, cut off at the bottom and black on the right: the iOS host reports the window scene's orientation where UIKit's `statusBarOrientation` no longer does.

## [0.3.0] - 2026-11-08

### Added

- `lota fuse --exclude PATTERN`, repeatable, leaves paths out of the app, and `Lota::Fuse::Options#exclude` holds the patterns.
- `rake ios:notices[PROJECT]` and `rake android:notices[PROJECT]` write a phone project's `NOTICES.txt`, and on Android copy OpenAL Soft's source into its `sources/` folder.
- The rest of `love.math`: `Lota::Math::BezierCurve` and every method of it, `Lota::Math::RandomGenerator` (`new`, `random`, `random_normal`, `seed`, `seed=`, `state`, `state=`), and `Lota::Math.random_normal`, `random_seed`, `random_state`, `random_state=`, `color_to_bytes`, `color_from_bytes`, `gamma_to_linear`, `linear_to_gamma`, `convex?`, `triangulate`, `perlin_noise`, `simplex_noise`, and the deprecated `noise`.
- `love.data`: `Lota::Data.compress`, `decompress`, `encode`, `decode`, `hash` (with no arguments still Ruby's `Object#hash`), `pack`, `unpack`, and `packed_size`, whose container `:data` returns a plain `Lota::Data`, as LÖVE returns a plain Data, and `Lota::Data::ByteData` (with `string=` and the writers of numbers, `float=` to `uint32=`), `Lota::Data::CompressedData` (with `format`), and `Lota::Data::DataView`.
- Every engine object has LÖVE's `release`, and its `__tostring` and `__eq` as `to_s` (`"Texture: 0x0127c3a4f0"`) and `==`.
- The gem carries Noise1234, which the noise functions link, under its public-domain dedication, and the notices name it.
- `love.font`: `Lota::Font::Rasterizer` (`new`, `height`, `advance`, `ascent`, `descent`, `line_height`, `glyph_data`, `glyph_count`, `glyphs?`), `Lota::Font::GlyphData` (`new`, `clone`, `width`, `height`, `dimensions`, `glyph`, `glyph_string`, `advance`, `bearing`, `bounding_box`, `format`), and `Lota::Font::TrueTypeRasterizer.new`, `BMFontRasterizer.new`, and `ImageRasterizer.new`; `Lota::Graphics::Font.new` and `ImageFont.new` also take a Rasterizer.

### Changed

- Apps' notices now name setdef as Lota's copyright holder.
- `lota fuse` builds with Fledge 0.9.0, was 0.6.0.
- **Breaking:** `Lota::Object` and `Lota::Data` are classes, LÖVE's root types: every engine object's class inherits from `Lota::Object`, and every Data's from `Lota::Data`, where they included them as modules. Neither has `new`, as LÖVE makes neither.
- **Breaking:** `Lota::Sensor.get_name` is `Lota::Sensor.name`, by rule 3; with no sensor type it is Ruby's `Module#name`.
- **Breaking:** what Lota's classes use to reach each other is no longer public: every engine object's `native`, every class's `from_native`, and helpers such as `Lota::Graphics.colored_text`, `Lota::Physics.shape`, and `Lota::Font.file_data`.
- `type_of?` takes a type's name as a Symbol (`texture.type_of?(:Drawable)`), and still as a String.

### Fixed

- `Lota::Event.restart` starts the game again under `bundle exec lota run`, where it ran `bundle` again and failed (`Could not find command "run"`).
- A game `lota fuse` built restarts, as a fused LÖVE game does, where it quit: its app's program runs again with the same arguments, and `Lota.restart` holds the value.
- `Lota::Graphics::Font.new(size, nil, dpiscale)` and `Font.new(data, size, nil, dpiscale)` ignore the DPI scale after a `nil` hinting mode, as LÖVE does, rather than using it.
- The phone and Windows builds' downloads retry a failed connection.
- A File `Lota::Filesystem.open_file` opens is closed once it is released or collected; it stayed open until the program ended, as Lota kept a reference to it of its own.
- `Lota::Graphics::Font.new`'s size, `Lota::Graphics::ImageFont.new`'s extra spacing, and `Lota::Graphics.stencil_state=`'s value take a Float and cut it toward 0, as LÖVE reads them, where they raised `TypeError`.
- `lota fuse` installs none of the game's gems: Bundler only locks them, and Fledge, which runs from a Gemfile of its own in `dist/fuse-tools`, compiles only the gems the app ships, so a gem with a C extension in the `development` or `test` group no longer compiles, or fails a build. A failed build of a game with gems now says what a compiler needs.
- `lota fuse` run under `bundle exec` no longer fails to lock: the Bundler commands it runs drop the setup of the bundle it runs in, which `bundle exec` names in `RUBYOPT` by its full path.
- On Android, a game keeps running when dark mode, the font's size or weight, the language, or the system's overlays change (as a new wallpaper's colours change them on Android 12 and later), and hears dark mode as `Lota.themechanged` and the language as `Lota.localechanged`; before, Android restarted the activity and SDL closed the app.
- On Android, a game keeps running when the display size (density) changes, and keeps the scale it launched with; before, Android restarted the activity and SDL closed the app.
- On Android, a game on Vulkan no longer crashes when it leaves the screen (Home, another app, the screen turned off, or a share sheet): the host waits for the game to pause before SDL releases its window, and the game stops while hidden and draws again when it returns.

## [0.2.2] - 2026-11-06

### Changed

- `lota fuse` builds with Fledge 0.6.0, was 0.5.1.

### Fixed

- A release's Windows gems are delivered again: the license record no longer reads LÖVE's version file, which the jobs that deliver a gem do not check out. The tag v0.2.1 was pushed and published nothing for this.

## [0.2.1] - 2026-11-06

### Added

- `Lota::Filesystem.append`, `directory_items`, `real_directory`, `exists`, `mount` (of a path, a `Lota::Data`, or a `FileData`) and `unmount`, `mount_full_path` and `unmount_full_path`, `mount_common_path` and `unmount_common_path`, `full_common_path`, `source`, `source_base_directory`, `working_directory`, `user_directory`, `appdata_directory`, `executable_path`, `canonicalize_real_path`, `symlinks_enabled?` and `symlinks_enabled=`, and `require_path` and `c_require_path` and their writers, which Ruby's `require` does not read.
- Every method of `Lota::Filesystem::File`: `open`, `open?`, `mode`, `filename`, `extension`, `size`, `read` (into a String or a `FileData`), `write`, `flush`, `eof?`, `tell`, `seek`, `set_buffer`, `buffer`, and `lines`; and `FileData#extension`.
- `Lota::Audio.pause`, `set_effect` (its settings as keywords) and `effect` (a frozen `Lota::Audio::Effect`), `active_effects`, `max_scene_effects`, `max_source_effects`, `effects_supported?`, `set_mix_with_system`, `playback_device`, `playback_devices`, `set_playback_device`, `recording_devices`, `set_output_spatialization`, `output_spatialization`, and `output_spatialization_filters`.
- `Lota::Audio::QueueableSource.new`, translating `love.audio.newQueueableSource` and returning a `Source`, whose `===` asks for a Source of the type `:queue`; and `Source#queue`, `set_filter` and `filter` (a frozen `Lota::Audio::Filter`), `set_effect`, `effect`, and `active_effects`.
- `Lota::Audio::RecordingDevice`, with `start`, `stop`, `data`, `sample_count`, `sample_rate`, `bit_depth`, `channel_count`, `name`, and `recording?`.
- Boot passes `t.audio.mixwithsystem` and `t.audio.mic` to the engine before the audio module opens, and sets the window's icon from `t.window.icon`, as LÖVE's boot does.
- `Lota::Mouse.cursor`, translating `love.mouse.getCursor`, and `Lota::Mouse::Cursor.new`, translating `love.mouse.newCursor`, of an image or an Array of them.
- Experimental: under Fledge's `fledge build android`, the source gem builds LÖVE's engine and the extension for Android's arm64-v8a and x86_64 into the app's `libfledgeext.so`, from a clone of Lota named with `--with-lota-source`, LÖVE's dependencies, SDL 3.4.10 among them, built by `rake android:deps` (`--with-lota-android-deps`), and Rice (`--with-rice-dir`); SDL and OpenAL Soft ship beside it as `libSDL3.so` and `libopenal.so`, the latter with its OpenSL ES backend.
- Phone hosts in the gem, `ext/lota/phone/host/ios` and `ext/lota/phone/host/android`, which a game's Fledge project copies and names under `ios: host:` and `android: host:`: SDL's startup files, SDL 3.4.10's Java classes, the Android Activity methods LÖVE's engine calls, and an opt-in for a game to handle Android's Back itself.
- `lota fuse` writes `app/NOTICES.txt` into every app: Lota's license, each library the platform's gem carries with its version, licenses, and notices of copyright, FreeType's credit, where OpenAL Soft's source archive is in the app, and the text of each license.
- Each precompiled gem carries `notices.json`, the manifest of what it carries, from which `lota fuse` writes those notices.

### Changed

- `lota fuse` stops on a Lota gem without `notices.json`, as every gem built before this release is.

### Fixed

- On Android, a game that draws with Vulkan, LÖVE's first choice there, runs in landscape as it does in portrait: LÖVE rebuilt its swap chain on every frame while the phone was turned, which took 60 frames a second down to 20 or 30.

## [0.2.0] - 2026-11-05

### Added

- `Lota::Physics::MouseJoint#target=` and `#target`, `#max_force=` and `#max_force`, `#stiffness=` and `#stiffness`, and `#damping=` and `#damping`, so a game can move a mouse joint.
- `Lota::Physics::Body#awake=`, `#active=`, `#transform` and `#transform=`, `#kinematic_state` and `#kinematic_state=`, `#angular_velocity=`, `#angular_damping=`, `#inertia=`, `#local_vector`, `#linear_velocity_from_world_point`, `#linear_velocity_from_local_point`, and the deprecated `#fixtures`.
- `Lota::Physics::Shape#filter_data=` and the deprecated `#shape`; `CircleShape#radius=`, `#point`, and `#point=`; `PolygonShape#points` and `#validate`; `EdgeShape#points`, `#next_vertex`, and `#previous_vertex` and their writers; `ChainShape#points`, `#point`, `#vertex_count`, `#next_vertex`, and `#previous_vertex` and their writers, and the deprecated `#child_edge`.
- `Lota::Physics::Contact#tangent_speed` and `#tangent_speed=`, `#destroyed?`, and the deprecated `#fixtures`; the deprecated `World#query_bounding_box`.
- Every method of `DistanceJoint`, `FrictionJoint`, `GearJoint`, `MotorJoint`, `PrismaticJoint`, `PulleyJoint`, `RevoluteJoint`, `RopeJoint`, `WeldJoint`, and `WheelJoint` in `Lota::Physics`: their lengths, limits, motors, springs, offsets, axes, anchors, ratios, and reference angles.
- `Lota::Physics.compute_linear_stiffness`, `compute_linear_frequency`, `compute_angular_stiffness`, and `compute_angular_frequency`.
- `lota fuse` ships the gems a game's `Gemfile.lock` locks, at those versions: pure Ruby, from Git, from the game's `vendor/cache`, and with C extensions, which compile on the building computer.

### Changed

- `lota fuse` builds with Fledge 0.5.1, was 0.5.0.
- **Breaking:** `lota fuse` refuses a game whose Gemfile has no `Gemfile.lock`, whose lockfile does not lock the platform it builds for, or whose lockfile locks another version of Lota; it fused a game with a Gemfile before, without the Gemfile's gems, and warned.

### Fixed

- A game keeps drawing while the system holds its window in a loop of its own, as Windows does while the player drags or resizes it: `Lota::Boot` hands each new frame to the event module's modal draw, as LÖVE's boot does, unless the game set `Lota::Event.modal_draw_callback=`.

## [0.1.3] - 2026-11-05

### Added

- `lota fuse [path]`, which builds a game folder with Fledge into an app for this computer's platform that runs without Ruby, with `--out`, `--identifier`, `--app-version`, `--icon`, and `--sign`; `Lota::Boot#read_settings` and `Lota::Boot.folder_identity`, which it reads a game's name and identity with.
- Experimental: under Fledge's `fledge build ios`, the source gem builds LÖVE's engine and the extension as static archives for the iOS device and Simulator, from a clone of Lota named with `--with-lota-source`, SDL3 built by `rake ios:sdl3` (`--with-lota-sdl3`), and Rice (`--with-rice-dir`); audio uses Apple's OpenAL framework there, as LÖVE's iOS build does.
- `Lota::Touch`, translating `love.touch`: `touches` (the ids of the fingers down, as Integers, optionally of one device type), `position`, `pressure`, `device_type`, and `mouse?`; boot opens it unless `t.modules.touch = false`, and `lota.touch` returns it.
- `Lota::Joystick`, translating `love.joystick`: `joysticks`, `joystick_count`, `background_events=` and `background_events?`, and the gamepad mapping database's `set_gamepad_mapping`, `load_gamepad_mappings`, `save_gamepad_mappings`, and `gamepad_mapping_string`; boot opens it unless `t.modules.joystick = false`, and `lota.joystick` returns it.
- `Lota::Joystick::Joystick`, LÖVE's `Joystick`, with every method of `wrap_Joystick.cpp`, its gamepad's buttons, axes, mappings, vibration, player index, and sensors among them. The joystick and gamepad callbacks (`joystickadded`, `joystickremoved`, `joystickpressed`, `joystickreleased`, `joystickaxis`, `joystickhat`, `gamepadpressed`, `gamepadreleased`, `gamepadaxis`, `joysticksensorupdated`) receive it, the same object each time.
- `Lota::Sensor`, translating `love.sensor`: `sensor?`, `enabled?`, `enabled=` (of a type and a setting), `data`, and `get_name`, which keeps LÖVE's prefix while rule 3's `name` would replace `Module#name`; boot opens it unless `t.modules.sensor = false`, and `lota.sensor` returns it.

### Fixed

- An engine object read back that a game had kept no reference to, such as each of `World#bodies` or `Body#shapes` read every frame, no longer comes back as the wrapper Ruby's garbage collector had already found dead, which the collector then freed while the game used it and crashed it.
- A `TextBatch` freed by Ruby's garbage collector on another thread is released on the main thread, as every other `love.graphics` object is; it was released where it was freed.
- The error screen stops every joystick's vibration and all audio, as LÖVE's does.
- The `aarch64-mingw-ucrt` gem renders with OpenGL as well as Vulkan; its SDL was built without OpenGL.

## [0.1.2] - 2026-11-04

### Added

- Precompiled gems for Windows with RubyInstaller's Ruby, `x64-mingw-ucrt` and `aarch64-mingw-ucrt`, which carry `OpenAL32.dll` and its source beside the extension and link every other library of LÖVE's into it.
- `Lota::Graphics::GraphicsBuffer`, LÖVE's `GraphicsBuffer`, and `Lota::Graphics::Buffer`, a module whose `new` translates `love.graphics.newBuffer` and returns one, with its format (a Symbol or an Array of Hashes, or `GraphicsBuffer::Format` records), its content (a count, an Array of numbers or of Arrays, or a `Lota::Data`), `vertex:`, `index:`, `texel:`, `shaderstorage:`, and `indirectarguments:`, `usage:`, and `debugname:`; and `GraphicsBuffer#set_array_data`, `clear`, `element_count`, `element_stride`, `size`, `format`, `buffer_type?`, and `debug_name`.
- `Lota::Graphics::Mesh.new`, translating `love.graphics.newMesh` in its three forms (standard vertices, a vertex format of your own, and attributes of buffers), with `set_vertices`, `vertex=` and `vertex`, `vertex_attribute=` and `vertex_attribute`, `vertex_count`, `vertex_format` (`Mesh::VertexFormat` records), `attribute_enabled=` and `attribute_enabled?`, `attach_attribute`, `detach_attribute`, and `attached_attributes` (an empty Array, as LÖVE's function returns an empty table), `vertex_buffer`, `flush`, `set_vertex_map` and `vertex_map`, `index_buffer=` and `index_buffer`, `texture=` and `texture`, `draw_mode=` and `draw_mode`, and `draw_range=` and `draw_range`. A vertex format of arrays, and a vertex format that names its attributes and gives no location, print LÖVE's deprecation notices.
- `Lota::Graphics::ParticleSystem.new`, translating `love.graphics.newParticleSystem`, with every method of `ParticleSystem` (its writers and getters, `colors=`, `sizes=`, `quads=`, `emission_area=`, and the ranges, which take one number or two), `start`, `stop`, `pause`, `reset`, `emit`, `update`, `active?`, `paused?`, `stopped?`, `count`, `move_to`, and `clone`.
- `Lota::Graphics::ComputeShader.new`, translating `love.graphics.newComputeShader` and returning a `Shader`; `ComputeShader === shader` asks `shader.stage?(:compute)`.
- `Lota::Graphics.draw` draws a `Mesh` or a `ParticleSystem`, placed by numbers or a `Lota::Math::Transform`; `Lota::Graphics.draw_instanced`, `draw_indirect`, `dispatch_threadgroups`, `dispatch_indirect`, and `quad_index_buffer`, translating `drawInstanced`, `drawIndirect`, `dispatchThreadgroups`, `dispatchIndirect`, and `getQuadIndexBuffer`.
- `Shader#send` takes a `GraphicsBuffer` for a texel or storage buffer uniform, and `Shader#buffer_format` returns the members of a buffer a shader declares as `Shader::BufferFormat` records.

### Changed

- LÖVE's `Mesh.cpp` is now compiled with a second patch of Lota's (`ext/lota/engine/mesh.patch`), which frees a Mesh's vertex data with `delete[]`, as it was allocated, where LÖVE's frees it with `delete`.

## [0.1.1] - 2026-11-03

### Fixed

- The `x86_64-linux-gnu` gem's libvorbis no longer needs glibc's `libmvec.so.1`, which the manylinux policy does not allow, so every library the Linux gems carry needs only glibc's and GCC's C++ runtime libraries that it allows.
- The `arm64-darwin` gem's frameworks keep only rpaths inside the gem, so a framework installed in `/Library/Frameworks` can no longer shadow the gem's `ogg.framework`.

## [0.1.0] - 2026-11-03

### Changed

- **Breaking:** `Lota::Graphics.canvas` returns an Array, as every function that can return several values does: `[]` while drawing goes to the window, the canvases set, or one Array of the targets and their options where LÖVE returns its table; take `.first` for the one canvas.

### Added

- `Lota::Native`, the compiled extension that binds LÖVE's engine, with `Lota::Native::RandomGenerator`.
- `Lota::Graphics::Canvas.new`, `Lota::Graphics.canvas=`, `Lota::Graphics.clear`, and `Lota::Graphics.readback_texture`, translating `love.graphics.newCanvas`, `setCanvas`, `clear`, and `readbackTexture`.
- `Lota::Graphics::Texture`, with `canvas?`; `Canvas.new` returns a `Texture`, as LÖVE 12's `newCanvas` does, and `Canvas === texture` asks `texture.canvas?`.
- `Lota::Graphics::Texture.new`, translating `love.graphics.newTexture` for an image from a file name, a `FileData`, or an `ImageData`, an Array of mipmaps, or a size with no pixels.
- `Lota::Graphics::Image.new`, translating `love.graphics.newImage`, which in LÖVE 12 is `newTexture`; `Image === x` is true for any `Texture`, canvases included.
- LÖVE's error messages name Lota's modules and methods (`Lota::Image`, `Lota::Window.set_mode`, `Lota::Image::ImageData#pixel`) where LÖVE's name Lua's (`love.image`, `love.window.setMode`, `ImageData:getPixel`), each method by the exact name ADR 001's rules give it.
- `Lota::Image::ImageData`, decoded from a `Lota::Filesystem::FileData` or a file name, with `width`, `height`, and `pixel`.
- `Lota::Filesystem::FileData.new(contents, name)`, translating `love.filesystem.newFileData`.
- `Lota::Graphics` raises `ThreadError` anywhere but the main thread, as LÖVE keeps `love.graphics` there.
- Graphics objects that Ruby's garbage collector frees on another thread are released on the main thread.
- Dependency on SDL3, FreeType, and HarfBuzz, from `love-apple-dependencies`, which `Lota::Native` now loads at run time.
- A precompiled gem for Apple Silicon macOS (platform `arm64-darwin`) and Ruby 4.0, carrying the compiled extension and the frameworks it loads, with their licenses recorded by the REUSE Specification (`REUSE.toml`, and the texts in `LICENSES/`), so `gem install lota` compiles nothing.
- Precompiled gems for Linux with glibc 2.35 or newer on x86_64 and arm64 (platforms `x86_64-linux-gnu` and `aarch64-linux-gnu`) and Ruby 4.0, carrying the compiled extension and the shared libraries it loads, built from source as LÖVE's own Linux CI builds them (SDL 3.4.10, FreeType 2.13.3 with bzip2 1.0.8, HarfBuzz 10.1.0, OpenAL Soft 1.24.3 with its source, libmodplug 0.8.8.5, libvorbis 1.3.7, libogg 1.3.5, and zlib 1.3), with their licenses recorded as the macOS gem's are; RubyGems picks the source gem on musl, such as Alpine Linux.
- On Linux, a game that is not fused saves in `$XDG_DATA_HOME/lota/<identity>`, or `~/.local/share/lota/<identity>`, where LÖVE's `love` saves in a `love` folder.
- The gem's homepage, source code, and changelog links, pointing at https://github.com/setdef/lota.
- The source gem stops at `gem install` with a message naming the precompiled gem, since it ships no LÖVE sources to build from.
- The `lota` executable: `lota run [path] [arguments]` runs the game in a folder, as `love path/to/game` does.
- A game is a folder of `conf.rb` and `main.rb`; `Lota::Boot` starts it in `boot.lua`'s order, calling `def Lota.conf(t)` with a `Lota::Settings` under LÖVE's names and defaults, which accepts and ignores settings LÖVE does not know and reads a setting never set as `nil`; `lota run` puts the folder on `$LOAD_PATH` and leaves the working directory alone.
- `Lota.run`, the game loop translated from `love.run`, calls the callbacks a game defines on `Lota` (`load`, `update`, `draw`, `quit`, `keypressed`, and the rest of LÖVE's), passing each only the arguments it declares and `nil` for a required parameter beyond LÖVE's (an optional one keeps its default), with Integers for the numbers LÖVE holds as integers (a mouse button, a resized window's size) and Floats for the rest; a game can define its own `Lota.run`.
- A private `Kernel#lota` returning `Lota`, and `Lota.filesystem`, `image`, `graphics`, `timer`, `event`, and `window` returning their modules, or `nil` when a module is not open, as when the settings turn it off.
- `Lota::Window.set_mode`, `title=`, and `title`, translating `love.window.setMode`, `setTitle`, and `getTitle`.
- `Lota::Timer.step` and `sleep`, and `Lota::Event.pump` and `quit`, translating `love.timer` and `love.event`; a quit's exit status leaves the event queue as an Integer, so `Lota::Event.quit(3)` exits with 3.
- `Lota::Event.restart` restarts the game, as `love.event.restart` does: `lota run` ends the game as a quit does, then runs itself again with `exec` (same process id, command, and arguments), and `Lota.restart`, for `love.restart`, holds the first value passed to `restart` (`nil`, a boolean, a Float, a String, or a table, as an Array or a Hash; `nil` on a normal start). A game that restarts every time it starts never ends, as in LÖVE.
- `Lota::Graphics.active?`, `origin`, `background_color`, `present`, `width`, `height`, and `dimensions`.
- `Lota::Graphics.rectangle`, `circle`, `ellipse`, `arc`, and `line`, translating `love.graphics.rectangle` (with rounded corners), `circle`, `ellipse`, `arc` (with its `:pie`, `:open`, or `:closed` arc mode), and `line`, in `:fill` or `:line` mode.
- `Lota::Graphics.draw`, translating `love.graphics.draw` for a `Texture`, a `Texture` through a `Quad`, or a `SpriteBatch`, with a position, angle, scale, origin, and shear.
- `Lota::Graphics::Quad.new`, translating `love.graphics.newQuad` with a texture or its size and an optional layer, with `viewport`, `viewport=`, `texture_dimensions`, `layer`, and `layer=`.
- `Lota::Graphics::SpriteBatch.new`, translating `love.graphics.newSpriteBatch` with its size and usage hint, with `add`, `set`, `clear`, `flush`, `texture`, `texture=`, `color`, `color=`, `count`, `buffer_size`, `draw_range`, and `draw_range=` (`nil` draws every sprite again); `draw_range` is `[]` while every sprite is drawn, as every function with several results returns an Array of all it returns.
- `Lota::Graphics::Texture#width`, `#height`, and `#dimensions`, translating `Texture:getWidth`, `getHeight`, and `getDimensions`, of the first mipmap or the one given; and `#render_to`, translating `Texture:renderTo`, whose function becomes a block, putting back the canvas set before even when the block raises.
- `lota run` checks `t.version` as `boot.lua` does: a version the engine is not compatible with prints LÖVE's warning and shows it in a dialog before the window opens.
- `Lota::Graphics.color=` and `color`, `line_width=` and `line_width`, and `line_style=` and `line_style`, translating `love.graphics.setColor`, `getColor`, `setLineWidth`, `getLineWidth`, `setLineStyle`, and `getLineStyle`.
- `Lota::Keyboard.down?`, translating `love.keyboard.isDown`, and `Lota.keyboard` returning `Lota::Keyboard`.
- `Lota::Graphics.print` and `printf`, translating `love.graphics.print` and `printf`, which draw a String or colored text with a position, angle, scale, origin, and shear, `printf` wrapped at a limit and aligned `:left`, `:center`, `:right`, or `:justify`, in the current font or a `Font` given before the position.
- `Lota::Graphics::Font.new`, translating `love.graphics.newFont` for LÖVE's default font at a size and for a TrueType font in a file or a `Lota::Filesystem::FileData`, with its hinting and DPI scale after the size or as keywords; and `Lota::Graphics.font=` and `font`, translating `setFont` and `getFont`, which until set is LÖVE's default font, Noto Sans at 13 pixels.
- `Lota::Graphics.default_filter=` and `default_filter`, translating `love.graphics.setDefaultFilter` and `getDefaultFilter`.
- `lota run` opens LÖVE's font module unless `t.modules.font = false`, as `boot.lua` opens `love.font`.
- `lota run` opens LÖVE's filesystem with the game's folder as its source, as `boot.lua` does, so a file name a game passes is read from its folder, and names its save directory after the folder, then after `t.identity` (with `t.appendidentity`).
- A game saves in the system's application data folder (on macOS, `~/Library/Application Support`), in a `Lota` folder under its identity, where LÖVE's saves in a `LOVE` one; a fused game, which `Lota::Boot.new(path, fused: true)` starts, saves under its identity alone, where LÖVE's fused game does.
- `Lota::Filesystem.identity=`, `identity`, `save_directory`, `fused?`, `fused=`, `create_directory`, `remove`, and `lines`, translating `love.filesystem.setIdentity`, `getIdentity`, `getSaveDirectory`, `isFused`, `setFused`, `createDirectory`, `remove`, and `lines`, whose iterator becomes an Enumerator.
- `Lota::Audio::Source.new`, translating `love.audio.newSource` with a file name or a `FileData` and `:static` or `:stream`, a `Lota::Sound::SoundData`, or a `Lota::Sound::Decoder`, with `play`, `stop`, `pause`, `playing?`, `pitch`, `pitch=`, `volume`, `volume=`, `looping?`, `looping=`, `channel_count`, and `get_type`; `Lota::Audio.play`, `stop`, `volume`, `volume=`, and `active_source_count`; and `Lota.audio` and `Lota.sound`, opened unless the settings turn them off, falling back to LÖVE's silent audio module, as LÖVE does, when OpenAL cannot open a device.
- `Lota::Mouse.y`, `position`, `x=`, `y=`, `position=`, and `down?`, translating `love.mouse.getY`, `getPosition`, `setX`, `setY`, `setPosition`, and `isDown`; and `Lota::Timer.delta`, translating `love.timer.getDelta`.
- Dependency on libvorbis, libogg, and libmodplug, from `love-apple-dependencies`, which the precompiled gem now carries, and on OpenAL Soft 1.24.3, which the precompiled gem carries as a framework of its own, a player can replace, with the release's source archive in `sources/` and its licenses recorded, as its license, the GNU Library General Public License, asks.
- `Lota::Mouse.system_cursor`, `cursor=`, and `x`, translating `love.mouse.getSystemCursor`, `setCursor`, and `getX`, with `Lota::Mouse::Cursor` and its `get_type`; and `Lota.mouse`, opened unless `t.modules.mouse = false`.
- `Lota::Math.random` and `random_seed=`, translating `love.math.random` and `setRandomSeed`, which draw from LÖVE's own generator; and `Lota.math`, opened unless `t.modules.math = false`.
- `Lota::Event.poll`, translating `love.event.poll`, as an Enumerator of each queued message's name and arguments that also takes a block; and `Lota::Event.push` and `clear`.
- `Lota::Object`, included by every engine object (`Texture`, `Font`, `ImageData`, `FileData`, `Cursor`), with `object_type` and `type_of?`, translating `Object:type` and `Object:typeOf`, with LÖVE's type names and parents, and `type`, another name for `object_type`, on every class but those with LÖVE's `getType` (`Body`, `Shape`, `Joint`, `Source`, and `Cursor`), which answer `get_type` and have no `type` or `type=`.
- `Lota::Font` and `Lota.font`, for LÖVE's font module, `nil` when `t.modules.font = false`.
- `Lota::System.clipboard_text=` and `clipboard_text`, translating `love.system.setClipboardText` and `getClipboardText`, and `Lota.system`; `lota run` opens the system module before `conf.rb`, as `boot.lua` does.
- LÖVE's error screen: an error a game raises prints the error and its Ruby backtrace and shows them in the game's window, as `love.errorhandler` does, until the player presses Escape or quits; Ctrl+C copies them. A game may define `Lota.errorhandler` to replace it; `Lota.errhand` is another name for the default handler.
- `Lota::Filesystem.info`, `read`, and `write`, translating `love.filesystem.getInfo`, `read`, and `write`: `info` returns a frozen `Lota::Filesystem::Info` with LÖVE's fields (`type`, `readonly`, `size`, `modtime`) or `nil`, and takes LÖVE's file type filter; `read` returns `[contents, size]`, and `write` `[true]`, or either `[nil, message]` when the file cannot be read or written.
- `Lota::Graphics.push`, which also takes a block and pops after it, `pop`, `translate`, `scale`, and `shear`, translating `love.graphics.push`, `pop`, `translate`, `scale`, and `shear`.
- `Lota::Graphics.background_color=`, `blend_mode=` and `blend_mode`, `canvas`, `color_mask=` and `color_mask`, `depth_mode=` and `depth_mode`, `front_face_winding=` and `front_face_winding`, `line_join=` and `line_join`, `mesh_cull_mode=` and `mesh_cull_mode`, `point_size=` and `point_size`, `scissor=` and `scissor`, `intersect_scissor`, `stack_depth`, `stencil_state=` and `stencil_state`, `gamma_correct?`, `wireframe=` and `wireframe?`, and `renderer_info`, translating LÖVE's drawing state; `scissor = nil`, `depth_mode = nil`, `stencil_state = nil`, and `color_mask = nil` reset them as the setters with no arguments do.
- `Lota::Graphics.points` and `polygon`, translating `love.graphics.points` (without colored points) and `polygon`, with coordinates as numbers or one Array.
- `Lota::Math::Transform`, translating `love.math.newTransform` and Transform's methods, `isAffine2DTransform` as `affine2d_transform?` and `__mul` as `*`; `clone` and `dup` make LÖVE's copy, `transformation=` and `matrix=` are writers, and `translate`, `rotate`, `scale`, `shear`, `reset`, `apply`, and `inverse_of` return the Transform.
- `Lota::Graphics.rotate`, `apply_transform`, `replace_transform`, `transform_point`, `inverse_transform_point`, `projection=`, and `reset_projection`, and `Lota::Graphics.push`'s Transform after the stack type.
- `Lota::Graphics.dpi_scale`, `pixel_width`, `pixel_height`, `pixel_dimensions`, and `flush_batch`, translating `love.graphics.getDPIScale`, `getPixelWidth`, `getPixelHeight`, `getPixelDimensions`, and `flushBatch`.
- `Lota::Graphics.stats`, `supported`, `system_limits`, `texture_formats`, and `texture_types`, translating `love.graphics.getStats`, `getSupported`, `getSystemLimits`, `getTextureFormats` (its settings as keywords), and `getTextureTypes`, each a frozen record with LÖVE's field names.
- `Lota::Record`: every record Lota returns (`Lota::Filesystem::Info`, `Lota::Window::Mode`, and the graphics queries) answers `[]` with a field's name, as a Lua table answers brackets, so `texture_types["2d"]` reads a field no method can name.
- `Lota::Graphics.capture_screenshot`, translating `love.graphics.captureScreenshot` with a block or anything that answers `call`, which receives the next frame as an `ImageData`, or a file name, which saves it in the save directory.
- `Lota::Graphics::Font#height`, `width`, `wrap`, `line_height` and `line_height=`, `filter` and `filter=`, `ascent`, `descent`, `baseline`, `glyphs?`, `kerning`, `fallbacks=`, and `dpi_scale`, translating Font's metrics, with a glyph's code point wherever LÖVE takes one.
- LÖVE 12's deprecated window settings work as in LÖVE: `t.window.highdpi` allows high DPI before the window opens, `t.window.display` chooses the display, and a number for `t.window.depth` is whether it is not zero; `Lota::Window.set_mode` and `update_mode` take them as `highdpi:`, `display:`, and `depth:`, and the first use of each prints LÖVE's deprecation notice, unless the game is fused, through `Lota::Deprecation`.
- `Lota::Window.high_dpi_allowed?`, translating `love.window.isHighDPIAllowed`.
- `Lota::Image::ImageData#encode`, translating `ImageData:encode`, which returns a `Lota::Filesystem::FileData` in `:png`, `:tga`, `:exr`, or another format LÖVE encodes, and with a file name also writes it to the save directory; with `Lota::Graphics.capture_screenshot`, a game saves a frame without Ruby touching its pixels.
- `Lota::Image::ImageData#dimensions`, `format`, `paste`, `linear?`, and `linear=`, and `Lota::Filesystem::FileData#filename`.
- `Lota::Filesystem.open_file`, translating `love.filesystem.openFile`, which returns `[file]` or `[nil, message]`, and `Lota::Filesystem::File`, with `close`.
- LÖVE's texture settings as keywords on `Texture.new`, `Image.new`, and `Canvas.new` (`mipmaps:`, `mipmapcount:`, `format:`, `linear:`, `msaa:`, `dpiscale:`, `readable:`, `canvas:`, `computewrite:`, `viewformats:`, `debugname:`, and, given a size, `type:`, `width:`, `height:`, and `layers:`), with LÖVE's errors for a setting or value it does not know; `Canvas.new` also takes a layer count, or its size as keywords alone.
- `Lota::Graphics::ArrayImage.new`, `CubeImage.new`, and `VolumeImage.new`, translating `love.graphics.newArrayImage`, `newCubeImage`, and `newVolumeImage`, each returning a `Texture` and matching with `===` a texture of its type.
- `Lota::Graphics::Texture#filter`, `filter=`, `mipmap_filter`, `mipmap_filter=`, `wrap`, `wrap=`, `depth_sample_mode`, `depth_sample_mode=`, `generate_mipmaps`, `replace_pixels`, `texture_type`, `format`, `mipmap_mode`, `mipmap_count`, `layer_count`, `depth`, `pixel_width`, `pixel_height`, `pixel_dimensions`, `dpi_scale`, `msaa`, `debug_name`, `readable?`, `compressed?`, `format_linear?`, and `compute_writable?`, translating Texture's methods.
- `Lota::Graphics.set_canvas`, translating `love.graphics.setCanvas` with several canvases, a mipmap or a layer, and its table of canvases with `depthstencil:`, `depth:`, and `stencil:` as keywords (`set_canvas(canvas, stencil: true)`), each target alone or as `[texture, layer: 2, mipmap: 1]`; `canvas=` takes what `set_canvas` takes without options.
- `Lota::Graphics.readback_texture` reads a slice, a mipmap, a rectangle, and into an `ImageData` given, which it returns.
- `Lota::Graphics.draw` places a drawable by a `Lota::Math::Transform`, and `Lota::Graphics.draw_layer` translates `love.graphics.drawLayer`.
- A `Texture` the engine returns again, as `Lota::Graphics.canvas` returns the canvas set, is the same Ruby object, as LÖVE returns the same object.
- `Lota::Audio::Source#position`, `velocity`, `direction`, `cone`, `volume_limits`, and `attenuation_distances`, each with its writer of several values; `relative?` and `relative=`, `rolloff`, `air_absorption`, and their writers; `seek`, `tell`, and `duration` in `:seconds` or `:samples`; and `free_buffer_count`.
- `Lota::Audio.position`, `orientation`, `velocity`, `doppler_scale`, and `distance_model`, with their writers, translating the listener's functions of `love.audio`.
- `Lota::Graphics::Shader.new`, translating `love.graphics.newShader` with one or two sources, file names, or `FileData`, and `defines:`, `debugname:`, and `write:`; `Shader#send` and `send_color` for numbers, booleans, vectors and matrices as Arrays, a Transform, Textures, and a `Data`, with a matrix layout of `:row` or `:column`; and `warnings`, `uniform?`, `stage?`, `local_threadgroup_size`, and `debug_name`.
- `Lota::Graphics.shader` and `shader=`, translating `getShader` and `setShader`, and `Lota::Graphics.validate_shader`, which returns `[true]` or `[false, message]`.
- `Lota::Graphics::TextBatch.new`, translating `love.graphics.newTextBatch`, with `set`, `setf`, `add`, `addf`, `clear`, `font` and `font=`, `width`, `height`, and `dimensions`; text and its colors are as `print` takes them, `add` and `addf` return an index counting from 1, and `Lota::Graphics.draw` draws one.
- `Lota::Graphics::ImageFont.new`, translating `love.graphics.newImageFont` for a file name, a `FileData`, or an `ImageData`, with extra spacing and a DPI scale; it returns a `Font`, and `ImageFont === font` is true of every `Font`.
- `Lota::Graphics::Text.new`, translating LÖVE 12's deprecated `love.graphics.newText`: it makes a `TextBatch` and prints LÖVE's deprecation notice; `Text === x` is true of every `TextBatch`.
- `Lota::Graphics::Font.new` makes a BMFont from its definition and images, as `Font.new(definition, images, dpiscale)`.
- `Lota::Graphics.print` and `printf` take a `Lota::Math::Transform` in place of the position and numbers.
- `Lota::Window.update_mode`, `mode`, `desktop_dimensions`, and `safe_area`, translating `love.window.updateMode`, `getMode`, `getDesktopDimensions`, and `getSafeArea`; `mode` returns the width, the height, and a frozen `Lota::Window::Mode` of the settings, with LÖVE's field names.
- `Lota::System.os`, translating `love.system.getOS`.
- `Lota::Window.display_count`, `display_name`, `display_orientation` (a Symbol), `fullscreen_modes` (frozen `Lota::Window::FullscreenMode`s), `fullscreen` (the flag and the type, an Array), `set_fullscreen`, `position`, `position=`, `icon`, `set_icon`, `vsync`, `vsync=`, `display_sleep_enabled?`, `display_sleep_enabled=`, `focus?`, `mouse_focus?`, `visible?`, `occluded?`, `maximized?`, `minimized?`, `maximize`, `minimize`, `restore`, `focus`, `request_attention`, `dpi_scale`, `native_dpi_scale`, `to_pixels`, `from_pixels`, `system_theme` (a Symbol), and the deprecated `close`, translating the rest of `love.window` but `showFileDialog` and `getPointer`.
- `Lota::Window.show_message_box(title, message, type = nil, attachtowindow = true)` and, with an Array of buttons for its third argument, `show_message_box(title, message, buttons, type = nil, attachtowindow = true, enterbutton: nil, escapebutton: nil)`, translating `love.window.showMessageBox`; the second form returns the button pressed, counting from 1.
- `Lota::Keyboard.scancode_down?`, `key_repeat=`, `key_repeat?`, `text_input=` (an Array of the flag and a rectangle, by rule 6), `text_input?`, `screen_keyboard?`, `screen_keyboard_visible?`, `scancode_from_key`, `key_from_scancode` (both Symbols), and `modifier_active?`, translating the rest of `love.keyboard`; `down?` and `scancode_down?` also take LÖVE's table of keys as one Array.
- `Lota::Timer.fps`, `average_delta`, and `time`, translating `love.timer.getFPS`, `getAverageDelta`, and `getTime`.
- `Lota::System.processor_count`, `memory_size`, `power_info` (the state a Symbol, then the percent and seconds), `open_url`, `vibrate`, `background_music?`, and `preferred_locales`, translating the rest of `love.system`.
- `Lota::Event.wait` (deprecated, as in LÖVE), `restart`, and `modal_draw_callback=`, translating `love.event.wait`, `restart`, and `setModalDrawCallback`; `restart` carries every argument, `nil` included, as LÖVE does, but not yet a Lota object.
- `Lota::Event.push`, `restart`, and a modal draw callback's results carry tables, as LÖVE's do: an Array or a Hash goes in, and comes out of `poll` and `Lota.restart` as an Array when its keys are 1 to n and as a Hash otherwise, its numbers Floats and its Symbol keys Strings; a table that holds itself raises LÖVE's "Cycle detected in table".
- `Lota.version` (the major, minor, and revision numbers and the codename, an Array), `version_compatible?`, `deprecation_output=`, `deprecation_output?`, and `_version`, `_version_major`, `_version_minor`, `_version_revision`, `_version_codename`, `_version_compat`, and `_os`, translating `love.getVersion`, `isVersionCompatible`, `setDeprecationOutput`, `hasDeprecationOutput`, and LÖVE's version fields, defined in `Lota::Info`, a public module that `Lota` extends.
- `Lota::Mouse.visible=`, `visible?`, `grabbed=`, `grabbed?`, `set_relative_mode`, `relative_mode`, and `cursor_supported?`; `Lota::Graphics.created?` and `reset`; and `Lota::Window.open?`.
- `Lota::Sound::SoundData.new` and `Lota::Sound::Decoder.new`, translating `love.sound.newSoundData` (from a file, a `FileData`, a `Decoder`, or a sample count, rate, bit depth, and channel count) and `love.sound.newDecoder` (from a file with `:file` or `:memory`, or a `FileData`).
- `Lota::Sound::SoundData#channel_count`, `bit_depth`, `sample_rate`, `sample_count`, `duration`, `sample`, `sample=`, `copy_from`, and `slice`; `sample` and `sample=` read and store as LÖVE's LuaJIT code does, in double precision.
- `Lota::Data`, LÖVE's root type Data, which `SoundData`, `ImageData`, and `FileData` include, with `size`, `string`, `perform_atomic` (whose function is a block), `float`, `double`, `int8`, `int16`, `int32`, `uint8`, `uint16`, and `uint32`, translating Data's `getSize`, `getString`, `performAtomic`, `getFloat`, `getDouble`, `getInt8` to `getInt32`, and `getUInt8` to `getUInt32`; and `Lota.data`, for love.data, which `lota run` opens unless `t.modules.data = false`.
- `clone` and `dup` make LÖVE's copy of a `SoundData`, `Decoder`, `ImageData`, `FileData`, or `Lota::Audio::Source`, translating each one's `clone`.
- `Lota::Image::ImageData.new(width, height, format = :rgba8, rawdata = nil)`, `#pixel=`, and `#map_pixel`, translating `love.image.newImageData` with a size, `ImageData:setPixel`, and `ImageData:mapPixel`, whose function is a block; `#pixel` now reads as LÖVE's LuaJIT code does, in double precision and with its position rounded down, as do `#pixel=` and `#map_pixel`.
- `Lota::Native::RandomGenerator#random_normal` takes a mean after the standard deviation.
- `Lota::Physics` and `Lota.physics`, translating love.physics, which `lota run` opens unless `t.modules.physics = false`: `World`, `Body`, `Shape` with `CircleShape`, `PolygonShape`, `EdgeShape`, and `ChainShape`, `RectangleShape.new`, whose `===` is true of every `PolygonShape`, eleven `Joint` classes from `DistanceJoint` to `WheelJoint`, and `Contact`, with the methods Lövetest's physics tests call, `meter`, `meter=`, and `distance`; `Body#get_type` and `#set_type`, `Shape#get_type`, and `Joint#get_type` translate `getType` and `setType`; `World#query_shapes_in_area` and `#ray_cast` take blocks, and an engine object read back twice is the same Ruby object.
- `Lota::Physics::World#callbacks=` and `#callbacks`, translating `World:setCallbacks` and `getCallbacks`, take and give back the four contact callbacks (begin, end, pre-solve, and post-solve), and `World#contact_filter=` and `#contact_filter` translate `setContactFilter` and `getContactFilter`; each is anything that answers `call`, receives only as many of LÖVE's arguments as it declares, and runs within `World#update` as LÖVE's do, and the World keeps it alive until another replaces it or the World is destroyed.
- Dependency on Box2D 2.4, which LÖVE bundles, now linked into `Lota::Native` with LÖVE's physics module, which Lota changes with a patch of its own (`ext/lota/engine/physics.patch`).
- `Lota::Sound::Decoder#decode`, `channel_count`, `bit_depth`, `sample_rate`, and `duration`.

[Unreleased]: https://github.com/setdef/Lota/compare/v0.10.0...HEAD
[0.10.0]: https://github.com/setdef/Lota/releases/tag/v0.10.0
[0.9.1]: https://github.com/setdef/Lota/releases/tag/v0.9.1
[0.9.0]: https://github.com/setdef/Lota/releases/tag/v0.9.0
[0.8.0]: https://github.com/setdef/Lota/releases/tag/v0.8.0
[0.7.1]: https://github.com/setdef/Lota/releases/tag/v0.7.1
[0.7.0]: https://github.com/setdef/Lota/releases/tag/v0.7.0
[0.6.0]: https://github.com/setdef/Lota/releases/tag/v0.6.0
[0.5.5]: https://github.com/setdef/Lota/releases/tag/v0.5.5
[0.5.4]: https://github.com/setdef/Lota/releases/tag/v0.5.4
[0.5.3]: https://github.com/setdef/Lota/releases/tag/v0.5.3
[0.5.2]: https://github.com/setdef/Lota/releases/tag/v0.5.2
[0.5.1]: https://github.com/setdef/Lota/releases/tag/v0.5.1
[0.5.0]: https://github.com/setdef/Lota/releases/tag/v0.5.0
[0.4.0]: https://github.com/setdef/Lota/releases/tag/v0.4.0
[0.3.1]: https://github.com/setdef/Lota/releases/tag/v0.3.1
[0.3.0]: https://github.com/setdef/Lota/releases/tag/v0.3.0
[0.2.2]: https://github.com/setdef/Lota/releases/tag/v0.2.2
[0.2.1]: https://github.com/setdef/Lota/releases/tag/v0.2.1
[0.2.0]: https://github.com/setdef/Lota/releases/tag/v0.2.0
[0.1.3]: https://github.com/setdef/Lota/releases/tag/v0.1.3
[0.1.2]: https://github.com/setdef/Lota/releases/tag/v0.1.2
[0.1.1]: https://github.com/setdef/Lota/releases/tag/v0.1.1
[0.1.0]: https://github.com/setdef/Lota/releases/tag/v0.1.0
