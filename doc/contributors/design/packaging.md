<!--
SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>

SPDX-License-Identifier: CC-BY-SA-4.0
-->

# How a Lota Game Ships

A player who downloads a LÖVE game never meets LÖVE or Lua. The developer "fuses" the game: they join the zipped game onto LÖVE's executable, which is a renamed `.exe` beside its DLLs on Windows, a renamed `.app` with the game inside on macOS, and an AppImage on Linux. At boot LÖVE notices that its own executable carries a game and runs it (`vendor/love/src/modules/love/boot.lua`, lines 76–96).

A Lota game needs more: a Ruby interpreter, Ruby's standard library, the game's gems, Lota's native extension, and LÖVE's engine with its libraries. Almost no player has Ruby. A player of a Lota game still sees exactly what a player of a fused LÖVE game sees: an app to double-click, with nothing to install. Fledge builds that app ([ADR 018](../adr/018.md)). This document says what goes into it and how.

## The runtime

Fledge (github.com/setdef/Fledge) publishes a runtime for each platform: Ruby with its whole standard library and default gems, and a launcher.

- The launcher is a small C program modeled on Ruby's own `main.c`. It embeds CRuby, as LÖVE's executable embeds Lua.
- It sets the player's own Ruby environment aside, so nothing on the player's machine changes the game.
- It runs Ruby on the process's main thread, as the engine needs ([engine.md](engine.md)).
- The standard library ships whole, as LÖVE ships the whole of Lua's, because a game that requires a library and finds it missing is broken. Bundled gems ship only when the game's Gemfile asks for them.
- On every platform its Ruby is one that Outfit builds, from the release of outfit-rb/builds that Fledge's `runtime/sources.yml` names. Lota's gems are built on the same version of Ruby, since a gem loads only in a Ruby of its ABI. Windows' is built with MinGW against the UCRT ("Windows builds with MinGW", below).
- Fledge has two runtimes for each platform. Lota uses the default one, whose licenses ask for no more than notices. The opt-in runtime also holds what writes a Linux AppImage, and GMP, under the LGPL, and another compression module for a Windows setup program, under the CPL, which makes one about a seventh smaller. Its licenses ask more of whoever distributes the app, and a game's developer is the one who distributes it, so Lota's tools can't accept them on the developer's behalf.

## Lota is an app

A developer's Ruby can be of any version, and a game made on one Ruby and shipped on another can break only for its players. So Lota is itself a console app that Fledge packs, with the runtime that a game's app has, and Fledge writes it as the gem `lota`. The developer's Ruby installs the gem and starts the app, and does nothing else. `rake package:app` builds it (`tasks/lota_gem.rb`), from the library gem that [Platform gems](#platform-gems) describes ([The apps that Lota builds](#the-apps-that-lota-builds)).

Fledge's launcher sets the developer's Ruby environment aside while Ruby starts, and then gives it back, so that the programs an app starts find it. A game would find it too, and Bundler reads it again when it sets up a game's gems. So `Lota::App` takes those variables out before the game starts.

What a game can `require` is what it can `require` in its players' app:

- A game in a folder with a `Gemfile` has the gems of its bundle. `Lota::App::Bundle` has Bundler set them up in the same process. Starting Ruby again under `bundle exec` would take longer, and on Windows leave one more process between the shell and the game. Unlike the players' app, it has every group, as `bundle exec` has, since a game may load its developer's tools while it's made.
- Any other game has Lota and the standard library. The gems that come with Ruby, such as `rake`, are in the runtime, but the app's bundle hides them, as a game's app does. A game in one file has no gems beside it or in it, so no `Gemfile` is read for one.

### Where a game's gems are

Lota never installs a game's gems. A developer does, with a ruby of Outfit's that is the same build as the app's, and only that ruby knows where they went: the folder depends on where the ruby is, on `GEM_HOME`, and, where a version manager's shim stands in for `ruby`, on the folder it is run in. So each time a game with a `Gemfile` starts, `Lota::App::ShellRuby` asks the `ruby` on the developer's `PATH`, in the game's folder. Bundler does the rest, and reads for itself a path that the game's own settings have.

Each way to find the gems without asking fails for some developer:

- The folder that Lota's gem is in has them only when the same ruby installed Lota, and any Ruby may.
- A folder of Lota's, or `vendor/bundle`, has them only after a developer points Bundler there, one step more than `bundle install`.
- mise's folder of installs has them only for those who use mise.
- The `ruby` on the `PATH`, followed to its folder, is a shim for many.

The answer decides nothing but where to look. The game runs on the app's Ruby, and a `ruby` that is another build, hangs, or fails counts as none: the game starts without its gems, and the error for a missing one says what that `ruby` was. The cost is that Ruby's start, tens of milliseconds, for a game with a `Gemfile` alone.

### One name, two gems

The library inside the app is a gem as well, with the same name, version, and platform as the app's gem. A `Gemfile.lock` that a developer's Bundler wrote locks `lota (VERSION-PLATFORM)`, and Bundler on Lota's Ruby finds a gem of exactly that name installed, so one lockfile serves both and nothing has to rewrite it.

The price is two files with one name, and the wrong one in a game's app would put a second Ruby in it. So which is which never rests on a name or a folder:

- `GemKind` tells them apart by what they hold.
- The fuser ships the library gem that it keeps, never one from the game's `vendor/cache`. It writes that gem's SHA-256 into the project's lockfile, whatever the game's lockfile or a gem server gave, and Fledge takes only a file that matches.
- A build that is given the app's gem as the library stops, since that gem has no manifest of Lota's notices at its top.
- A release refuses a library gem (`Release#assemble`).

A developer can also write a Fledge project of their own with `gem "lota"` in its `Gemfile`, and Bundler then locks the app's gem. Their app needs the library alone, and the file of the library gem is in the app's gem, where Fledge keeps the file of each gem that an app ships. So one gem, under the one SHA-256 in their lockfile, has all that Fledge needs, and nobody publishes a second name or has to know of the library. `rake package:app` stops when that file isn't there or isn't the library that it was given, since nothing in Lota reads it and a change of Fledge's could take it away unseen. Fledge 0.37.1 doesn't look for it: it puts the whole app in theirs, which has two Rubies and can't load Lota ([setdef/Fledge#733](https://github.com/setdef/Fledge/issues/733)).

A third gem has the name `lota` and no platform. Fledge writes one for each app, which stops at install and says that the app has no build for the computer. A phone build takes a gem of that name too, Lota's source gem, so a release publishes the source gem in the place of Fledge's, and its `extconf.rb` does what Fledge's does on a desktop. It asks for no version of Ruby: RubyGems would stop at the version, and the person would never learn that no Ruby helps on their computer. It also stops `bundle install` and `fledge build` where Lota does have a build: Bundler can lock `ruby` and the platform of the computer it runs on alone, and a project then takes the source gem on every other system. So the message tells the two cases apart, and gives the command that locks the build.

## Platform gems

Lota builds its native extension as a precompiled gem for each platform, the library gem, with LÖVE's engine libraries beside it. A native gem has to match the Ruby it loads into, so each Lota gem names the Ruby versions it was built for, and a new Fledge Ruby needs a matching Lota gem first. Lota's continuous integration builds one for every supported platform, and from it the app's gem, which a release publishes.

A library gem holds what its extension is compiled from, in `ext/`, though it compiles nothing at install, and it leaves out what no desktop app is built from: the phone hosts and whatever else only a phone build reads, and `sig/_internal/`, which RBS skips. A phone build takes the source gem or a clone's files. The hosts' Java sources were the deepest files of an app, and on Windows Fledge can't write a setup program once a file's full path reaches 260 characters. The extension's source stays, since whether an app may go without it is a licensing decision, and those are the maintainer's.

Lota runs on Ruby 4.1. `lota.gemspec` asks for 4.1.0 or later, and each precompiled gem also stops below 4.2 (`tasks/native_gem.rb`), so RubyGems refuses it on a preview of 4.1. The maintainer chose 4.1 on 2026-11-09, while it was a preview. Neither a player nor a developer installs that Ruby, since the apps have Fledge's. Lota's threads need it: Ruby 4.0 keeps one list for `rb_gc_register_address` that every Ractor changes with no lock, and Rice registers every object it holds there ([engine.md](engine.md), "Threads and Ractors"). Every 4.1 release has one ABI, so a gem built on 4.1.0 loads in each.

The platforms are:

| RubyGems platform | Machine |
|---|---|
| `arm64-darwin` | Apple Silicon Macs, macOS 26 and newer |
| `x86_64-linux-gnu`, `aarch64-linux-gnu` | Linux with glibc |
| `x64-mingw-ucrt`, `aarch64-mingw-ucrt` | Windows, with Outfit's Ruby |

macOS 26 is the minimum because the Ruby in Fledge's Mac runtime is built for it. The library gem has the same minimum. On Linux for ARM64, Fledge's default runtime needs glibc 2.39, so Lota's app needs it there, though the library gem is built for 2.35.

Intel Macs and musl Linux wait: Fledge builds no Intel Mac runtime, and few players run Alpine.

Phones and tablets are a target: iPhones, iPads, and Android phones and tablets are among the largest places games are played. Fledge builds a gem's native extension as a library of the app's own, a framework on iOS, which Ruby loads when the game requires it, and Lota's phone build compiles LÖVE's engine for each iOS slice and Android ABI, against libraries built for each. No Lota gem targets a phone yet, and the fuser makes apps only for the computer it runs on, so a phone app is built from a clone of Lota, as `doc/guide/phones.md` describes. The app is the Xcode or Gradle project Fledge writes, with the hosts in Lota's gem (`ext/lota/phone/host`) laid over it, and the developer builds and signs it in their own tools. On iOS, sound plays through Apple's OpenAL framework, as in LÖVE's iOS build, so no LGPL code is in an iOS app. An iOS app holds one copy of SDL, which the host starts the app with and the extension draws with: Fledge makes a framework of `libSDL3.a`, as of any static library an extension links from outside its gem's folder, and both link it. LÖVE's engine and its other libraries need one another, so the extension links them from the folder it builds in, and they are in it alone (`ext/lota/phone/ios.rb`). Neither phone restarts a game by `exec`: iOS lets no app run a program, and on Android a process that replaces itself with `exec` is no longer run as the app (Fledge's docs/contributors/design/phone-runtimes.md, "The ruby program on Android"). So `Lota::Event.restart` runs a phone game again in its process, as it runs every game ([game.md](game.md), "Restarting").

## Windows builds with MinGW

Lota builds LÖVE's engine and its libraries with MinGW, against the UCRT. A native gem has to match the Ruby it loads into, and Fledge's Windows Ruby, Outfit's, is built that way. LÖVE's own Windows builds use Microsoft's compiler, which would need a Ruby built with it, and neither Lota nor Fledge builds one; the maintainer chose MinGW on 2026-11-02. Lota builds the libraries from source at the versions LÖVE builds against, not from MSYS2's newer packages, which keeps OpenAL Soft the only LGPL library in a game. x64 builds with GCC and ARM64 with clang, as each one's Ruby is built, and no change to LÖVE's source is needed for either.

- The gem carries the compiler's runtime linked in, libstdc++ or libc++, and winpthreads.
- Ruby's MinGW import library exports some of Windows' own functions, such as `Sleep`, under Ruby's DLL. So each extension links kernel32 first, and the gem build refuses a binary that takes a kernel32 function from Ruby, or imports a DLL that is neither the gem's, Ruby's, nor one of Windows' own (`NativeFormat::PE`).
- A build that differs from LÖVE's own can behave differently. [windows.md](../windows.md) says how CI and a Windows PC check it.

## `lota`

`lota path/to/game` runs a game, as `love path/to/game` does ([game.md](game.md)), and `lota` takes nothing that `love` doesn't. LÖVE has no command that makes an app of a game, and Lota's is an app of its own, the fuser ([A game in one file](#a-game-in-one-file)). Releases up to 0.10 had the command `lota fuse`, so someone who types it where nothing is called `fuse` reads what to do instead. The no-game screen would open a window and not say it. A game in a folder of that name runs as any other.

## What an app's project has

Fledge builds a project, with a `Gemfile`, a lockfile, and an entry script, and a game's folder is none of those. `Lota::Fuse`'s own methods say what every app's project has, and the fuser (`Lota::Fuser`) writes the project of a game's app with them. The project:

- has the game in a folder named for its identity, so a game without `t.identity` does not save under Fledge's `app` folder name ([game.md](game.md));
- starts from an entry script that turns YJIT on where the runtime has it, since Fledge's launcher doesn't, and boots the game as a fused game, `exit Lota::Boot.new(game_dir, ARGV, fused: true).call`;
- lists the game in `ship-ignored` of its `fledge.kdl`, so that the app holds what the game's own `.gitignore` ignores;
- never has the game's `t.version` for the app's version, because `t.version` names the version of LÖVE the game was written for.

An app runs only on the platform it was built on. Fledge can build for another platform (`fledge build --target`), from a lockfile that locks every gem for it, and an app's project has only the Lota gem of the platform it is built on. A developer who wants every platform's app has a continuous integration runner of each.

The app gets the default group of the game's Gemfile, as Fledge decides for every app, and the groups that Bundler's `with` names for the game's folder. Lota doesn't add a rule about groups.

An app carries a Ruby interpreter, the standard library, and LÖVE's engine, so it is larger than a fused LÖVE game: about 93 MB unpacked on macOS, as a spike measured it before 2026-11-02, with no run cited.

## The apps that Lota builds

The fuser, Lota's app, and the gem that developers install are apps too, which `rake fuser`, `rake player`, and `rake package:app` build. None has a gem beside Lota, so an instance of `Lota::Fuse` builds them all from a folder that the task writes, with a `Gemfile` that asks for Lota alone, and each task adds what its app has beyond that (`tasks/fuser_app.rb`, `tasks/player_app.rb`, `tasks/lota_gem.rb`).

They can't be built with the fuser, since one of them is the fuser. So the build has Bundler get Fledge, from a bundle of its own that pins a release (`Lota::Fuse::FLEDGE_REF`), with a lockfile that has the SHA-256 of Fledge's gem for each platform. Fledge's gem holds the whole Fledge app, its Ruby included, and depends on no other gem, so Bundler installs one file and compiles nothing. The bundle is apart from the project's, or the app would ship a second Ruby. The gem goes into a cache of Lota's (`BUNDLE_PATH`), not among the contributor's gems, where its `fledge` command would come before one they installed another way.

Fledge's guide for a tool that builds apps has it download the release's archive instead, check it against `SHA256SUMS`, and unpack it. The gem is the same app from the same release. With it, Bundler does the download, the retries, the time limits, the proxy, and the check of the SHA-256, all of which Lota would otherwise have code for, and a file that RubyGems.org served in the place of Fledge's would differ from the checksum in Lota's lockfile. A gem of Fledge's among Lota's own dependencies would go into every app.

## Checking an app

An app checks that its code and gems load when its program is given `--lota-check` first (`Lota::LoadCheck`). `Lota::Boot#call` reads it, so every app has the check with nothing in its entry script, one from a Fledge project of a developer's too.

- **It is an argument, not a variable in the environment.** A variable that stays set in a shell would keep every app started there from opening its window, and setting one for a single command takes a different line in each shell. LÖVE's own switches are arguments too.
- **It has Lota's name in it, and counts only as the first argument,** since LÖVE gives a game whatever arguments it doesn't read itself, and a game may have a `--check` of its own.
- **`lota` doesn't read it,** since `lota` takes only what `love` takes, even with `--fused`.
- **It isn't a second program in the app.** Each app would carry one, and a developer's Fledge project would need it written.
- **The fuser doesn't run it.** A game that makes an image as main.rb loads works in its app, and fails the check, so the fuser would warn of an app with nothing wrong in it.

The modules open as they do for a player, on SDL's `dummy` video driver and OpenAL Soft's `null` one. Leaving the window module closed instead would make `Lota::Window` fail in games that ask it something as they load.

## A game in one file

A LÖVE game can also be handed out as a `.love`, its folder zipped, which LÖVE's own app plays when it is opened with it or dropped on its "no game" screen (`vendor/love/src/modules/love/boot.lua`, lines 52–60). A Lota game is handed out the same way, as a `.lota`, as the maintainer decided on 2026-11-13. [sharing.md](../../guide/sharing.md) says how to make one, and [files.md](../../guide/files.md) what Lota refuses in one.

`lota game.lota` plays one (`Lota::Archive`). The engine reads the archive through PhysFS, as LÖVE's does, and Lota unpacks it whole into a cache folder and runs the game's Ruby from there. Ruby's `require` loads code only from real files, and Fledge runs no program through a virtual filesystem, so the game's `require`, `require_relative`, `__dir__`, `File`, and error messages behave as they do from its folder. A hook on `require` that read the zip in place would have to rewrite `require_relative`, would give `__dir__` a path `File` cannot open, and would lose the highlighted line in error messages.

A `.lota` holds Ruby files and assets and no native code, as LÖVE cannot load a native module from a `.love` either (`vendor/love/src/modules/filesystem/wrap_Filesystem.cpp`, line 1011). Its code may require Lota, Ruby's standard library, and the gems the player app ships. Its extension is not `.love` because LÖVE's app cannot run Ruby, and an app Fledge builds is offered for a file type without becoming its default, so a shared extension would open LÖVE's app.

Two apps are built with Fledge, the player app (`rake player`) and the fuser (`rake fuser`):

- **A player app**, for desktops and Android, and none for iOS, as LÖVE ships none. It plays a `.lota` opened with it or dropped on its "no game" screen, and adds nothing to what LÖVE's app does. It carries no developer's signature, as LÖVE's carries none, so a player who downloads it gets past the system's refusal for such apps by hand. From 2027 an Android app installed outside Google Play needs a developer registered with Google.
- **A fuser app**, for each desktop. A `.lota` dropped on it becomes an app of its own through `fledge build`, run by the Fledge that `build-tools` in the fuser's `fledge.kdl` puts in it. The person may have no Ruby, Git, compiler, or network, so the fuser holds all that a build of a game without gems takes: the Lota gem it runs on, which Fledge uses as it was compiled; its own Gemfile and lockfile, which ask for Lota alone and are the new app's too, so Bundler has nothing to do; and the files of the runtime that Fledge would download, which `rake fuser` takes from the cache of a build of an empty program. The build gets a cache of its own that starts with those files, so it leaves nothing on the person's computer but the app. The game goes in without its `.gitignore` files, for which Fledge would ask Git. The app runs only on the system it was made on. A game's gems are the one thing the fuser can't hold ("A game with gems", below). A CI pipeline runs the same program, given options, rather than calling Fledge from a script of its own, so the project Fledge builds, its entry script, `fledge.kdl`, and notices, is written in one place.

On Windows, makensis, which Fledge runs to write the setup program, opens no file at a path of 260 characters or more, long paths enabled or not, and Fledge then writes no app. So the fuser measures the app's longest path before it has anything downloaded or built (`Fuser::AppPaths`), from its own `ruby` folder, which the new app gets too, and the project. A gem's files aren't known until Fledge gets them, so a failed build of a game with gems only says what that failure of makensis means.

The fuser asks Fledge for one installer for each system, a `.dmg`, a setup program, and a `.deb`, all of which Fledge writes on its default runtime with nothing installed on the computer that builds. No option chooses among them. A person who drops a game has nowhere to ask for one, and may not know that their players need it, and an installer that only an option writes is one that a CI job can silently lack. An `.rpm` and an MSIX package, which Fledge could write too, stay out: a player whose system takes neither the `.deb` nor the setup program has the archive, and an MSIX package needs a publisher, which only the developer can give. When Fledge can't write the installer, it doesn't write the app either, and the person reads what Fledge says.

### A game with gems

For a game that asks for gems, the fuser writes a project that evaluates the game's `Gemfile` and starts from its lockfile (`Fuse::GameGems`), and has the Bundler in its Fledge lock it, with `fledge bundle`. Fledge then gets the gems, checks each against the lockfile, and compiles those that have to be.

These ways of getting the gems into the app lost:

- **The lockfile with Lota's lines written into it, and no Bundler.** It would ask no server about gems that a lockfile already has in full. Lota would have to keep up a writer of Bundler's format, and a lockfile without checksums, or one that locks a gem's builds for other systems, needs Bundler all the same.
- **Every gem inside the `.lota`,** from `bundle cache`. The person who drops the game would need no network. The developer would have one more step and a larger file, and a gem with no build for the system still has to compile. The fuser does use what a game's `vendor/cache` has.
- **The fuser's own Ruby and Bundler, installing the gems for Fledge to copy.** A gem would compile twice, since Fledge compiles for the runtime itself, and a `.lota` could change the fuser.
- **Adding a platform that the lockfile lacks.** Bundler can, with the network. The app would then have builds that its developer never locked, with whatever checksum a server gave that day.

Which groups an app gets is in the `Gemfile` and in no lockfile, so the fuser has Bundler evaluate the `Gemfile` before anything else (`Fuser::Gems`). That is how it knows a game that lists only its developer's tools, whose app is built as if there were no `Gemfile`, with no network. It also knows then most of what can go wrong, and says so before anything is downloaded. A `Gemfile` is Ruby, and evaluating it gives a game nothing that it didn't have, since the fuser runs its `conf.rb` to read its name. Of a game's settings for Bundler, only `with` and `without` reach the build. The rest could name another server, or options for a compiler.

- **Traps.** The fuser reads `conf.rb` before the gems are there. A `conf.rb` that requires one would raise, and the app would be named for the archive, so the fuser refuses such a game. What Bundler and Fledge download goes in the build's own cache, Bundler's `BUNDLE_USER_CACHE` too, or a build would leave files in the person's home.
- **What Fledge says stays Fledge's.** Only a build finds out that a gem doesn't compile. Fledge says whether a compiler is there, and how to install one, and the fuser adds the names of the game's gems, which Fledge leaves out when Windows has no MSYS2. Fledge writes nothing to the output folder before every gem has compiled.
- **Bundler resolves the groups that stay out too,** so a tool from Git needs Git, in a game that ships a gem.

Android has no drop and no path to hand a program, and installs only a signed APK. Its player app (`rake android:player`) is a Fledge phone project with a host of its own, Lota's Android host with one more activity, since a game's app must open no file. LÖVE's Android app hands `love` the `content://` URI, which LÖVE reads through SDL. Lota's activity hands Lota a copy instead: Lota unpacks a game from a file it reads by path, and the copy keeps the file's name, which the game saves under. Android matches a file by its type, has none for `.lota`, and often gives a URI without the file's name, so the app is offered for every file of unknown type.

The player app looks for no game added to it, as LÖVE's app finds a fused game. On macOS, Fledge seals every app it signs without a developer's identity, and a downloaded app whose seal an edit broke is refused as damaged, with no way past, where an intact sealed app gets the ordinary refusal for an unsigned one ([Fledge's research note](https://github.com/setdef/Fledge/blob/trunk/doc/contributors/research/2026-11-13-mac-seal.md)). So the fuser makes a game into an app, and nobody does it by hand as LÖVE's wiki describes.

## Signing on macOS

The macOS app is code-signed with the hardened runtime. Ruby's JITs mark memory executable with plain `mprotect` rather than `MAP_JIT`, so Fledge's signature carries `com.apple.security.cs.allow-unsigned-executable-memory` and `com.apple.security.cs.disable-library-validation`. LÖVE's own macOS build already declares the first (`vendor/love/platform/xcode/love.entitlements`). YJIT runs under both, signed ad hoc. Whether notarization accepts them under a Developer ID signature is confirmed when Lota first signs one.

Under the macOS App Sandbox, a fused game runs with YJIT on and no entitlement but `com.apple.security.app-sandbox`, and saves inside its container, as a sandboxed LÖVE game does. It restarts in its process, as every game does, which matters there: on macOS 15 the sandbox kills a restart by `exec` ([game.md](game.md), "Restarting"). The fuser doesn't add the sandbox entitlement. A developer who wants it gives it to Fledge in a project of their own (`macos { entitlements }`).

## Licenses and notices

Lota is AGPL-3.0-or-later; LÖVE's Zlib license permits that. A fused game ships Lota itself, and with it Lota's license, so a developer who distributes a game offers Lota's Corresponding Source. Fledge is MIT-licensed, and asks only that its notices stay in the app.

`Lota::Fuse` writes the `NOTICES.txt` of Lota's own apps from the library gem they ship: Lota's license statement, then each library that gem has in it, with its licenses and copyright notices, and the text of each license. The fuser gives its own `NOTICES.txt` to each app it makes, since that app has the very gem that the fuser has, at the same path. No option changes it.

- OpenAL Soft is LGPL, so it ships as a separate library a player can replace, with its source archive inside the app.
- FreeType's license asks for a credit in a product's documentation, so the notices carry one.
