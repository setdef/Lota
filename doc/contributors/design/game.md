<!--
SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>

SPDX-License-Identifier: CC-BY-SA-4.0
-->

# How a Lota Game Is Laid Out and Run

A LÖVE game is a folder. Its `main.lua` defines callbacks as functions on the global `love` table (`function love.update(dt)`). An optional `conf.lua` defines `love.conf(t)`, which LÖVE calls with a table of settings before it loads any module or opens the window (`vendor/love/src/modules/love/boot.lua`, lines 178–256). `love.run` then calls each callback that exists and skips the rest (`callbacks.lua`).

A Lota game is laid out the same way, in Ruby, as the maintainer decided in October 2026. This document says how a game is found, configured, called, and restarted, and where it saves.

## A game is a folder

A game is a folder holding `main.rb` and, optionally, `conf.rb`. `lota path/to/game` runs the game in the folder given, as `love path/to/game` does, and `lota .` the one in the current folder. It runs in the order `boot.lua` does:

1. Load `conf.rb`, if present.
2. Call `Lota.conf` with the settings.
3. Bring up the modules and the window.
4. Load `main.rb`.
5. Run the loop.

## The loop is LÖVE's, in Ruby

`love.run`, callback dispatch, error handling, and the boot sequence are Lua in LÖVE: `modules/love/boot.lua` and `callbacks.lua`. When `load`, `update`, `draw`, and `errorhandler` run, and in what order, is part of LÖVE's behavior. Lota ports those files to Ruby line by line, with SPDX snippet markers (`Zlib`) on the ported code.

## Callbacks are methods on `Lota`

Where Lua defines a function on the `love` table, Ruby defines a method on the `Lota` module:

```ruby
# conf.rb
def Lota.conf(t)
  t.title = "Sample Game"
  t.window.width = 1280
  t.window.fullscreentype = :exclusive
  t.modules.physics = false
end

# main.rb
def Lota.update(dt)
  return if paused
  player.move(dt)
end
```

Ruby methods do everything LÖVE code does with its callbacks:

| LÖVE | Lota |
|---|---|
| `function love.update(dt)` | `def Lota.update(dt)` |
| `love.draw()` | `Lota.draw` |
| `if love.update then` | `if Lota.respond_to?(:update)` |
| `return` inside a callback | `return` inside the method |
| saving and wrapping `love.update` | prepending a module to `Lota.singleton_class` and calling `super` |

A game-state library for Lota wraps callbacks with `prepend` where a Lua one reassigns a table field.

A method is the most faithful translation of a function on `love`: a tutorial's callbacks keep their shape line for line, and so does every use above. Callbacks registered as blocks were the maintainer's first preference, as closer to idiomatic Ruby, until a test showed that `return` inside a stored block raises `LocalJumpError` once the block outlives the code that defined it, and Lua games return early from callbacks routinely.

## A callback gets the arguments it declares

Lua passes a callback every argument LÖVE has, and the callback ignores the ones it does not declare: `function love.keypressed(key)` receives three. Lota's loop passes as many of LÖVE's arguments as the method declares, so `def Lota.keypressed(key)` receives the key alone.

- A method that takes a splat receives them all.
- A required parameter LÖVE does not pass receives `nil`, as Lua pads missing arguments with `nil`.
- An optional parameter LÖVE does not pass keeps the default its author wrote. Lua has no defaults to follow, and Ruby the language comes first.
- LÖVE passes no keywords, so a keyword parameter needs a default.

A game that calls its own callback calls an ordinary Ruby method, with Ruby's usual argument checks.

## What the signatures say of the callbacks

RBS can't say "a method with as many of these parameters as its author wants". Steep 2.2.1 compares a `def` with the one type its declaration has, and an overloaded method's types become one before it compares. It accepts any parameters only for `(?)`, and then gives none of them a type. So `sig/lota/callables.rbs` declares the callbacks with `(?)`, and a developer who runs Steep on a game hears nothing of a callback that takes one argument of three, and hears of a name misspelled, which Steep calls undeclared. Steep doesn't check what the game does with the arguments until the project's own signatures declare its callbacks, with the types that the reference lists (`Lota::DefaultCallbacks`).

- **The callbacks come from a module that Lota extends itself with,** and not from the declaration of `Lota`. RBS lets a project declare again only what a module it extends declares; a second `def self.update` in `Lota` itself is an error. `Info` includes the interface of the callbacks because it's the last such module. What it says of `run`, `errorhandler`, `errhand`, and `threaderror` then comes before the types that `DefaultCallbacks` has for Lota's, whose bodies Steep still checks by those.
- **`load` is declared there too,** so that Steep doesn't take a game's `Lota.load` for `Kernel#load`.
- **`conf` has its type, `(Settings t) -> void`.** A `conf` that ignores the settings does nothing, so every one takes them. Ruby is silent about a misspelled setting, and Steep isn't. It also reports a setting that LÖVE doesn't know, which the game may set and Lota ignores.
- **`run` and the error handlers may return anything, `top`.** Steep takes the `return` of a lambda for one of the method around it, so for a narrower type it would call a frame's status a wrong frame. `super()` and `super(error)` return a frame, by an overload. Steep reports a game that calls what a bare `super` returns, since it takes that for any of the overloads.

These lost:

- **All of LÖVE's arguments, required or optional.** Steep reports every callback that takes fewer, or takes as required what is optional.
- **An overload for each number of arguments.** Steep makes them one type, whose parameters are all optional.
- **No declaration.** Steep reports every callback as undeclared, and `Lota.load` as an incompatible `Kernel#load`.

`test/game_signatures_test.rb` runs Steep on the README's games and on others, and has a case for each thing that Steep can't tell, which fails once a release of Steep can.

## `lota` is always there

Lota defines a private `Kernel#lota` that returns `Lota`, as Ruby's own `puts` and `require` are private `Kernel` methods. Each module has a lowercase accessor: `Lota.graphics` returns `Lota::Graphics`. So a tutorial's `love.` becomes `lota.` and nothing else changes: `def lota.update(dt)`, `lota.graphics.rectangle(...)`.

Being private, `lota` adds no method to other objects' public interfaces. Its only cost is reserving the name everywhere, as `puts` does. The core API therefore has two spellings for the same modules. `Lota::Graphics.rectangle(...)` stays the idiomatic one, by translation rule 1 ([translation.md](translation.md)).

A module the settings turn off is `nil` through its accessor (`lota.timer` with `t.modules.timer = false`), as `love.timer` is `nil` in LÖVE.

## The settings keep LÖVE's names

`t` has a reader and a writer for each of `boot.lua`'s settings, nested as in Lua (`t.window.width`).

- Enum strings become symbols, by translation rule 9.
- LÖVE's settings names are lowercase words run together (`fullscreentype`, `minwidth`, `usedpiscale`). Translation rule 13 converts only camelCase, so they keep LÖVE's spelling.
- A setting LÖVE does not know is accepted and ignored, as LÖVE ignores unknown keys in its table. A translated `conf.lua` with keys of its own still runs.
- Reading a setting that was never set returns `nil`, as reading a missing key does in Lua.

Lota does not add a renderer fallback to the engine's, so that a game gets the same renderer in Lota as in LÖVE. The engine tries the next renderer only when it cannot create a graphics module (`createInstance` in `src/modules/graphics/Graphics.cpp`), not when the window then fails to open. A game that may meet an unusable Vulkan leaves it out with `t.graphics.excluderenderers`, as in LÖVE.

## `require` looks in the game folder

The `lota` program puts the game folder on `$LOAD_PATH`, as LÖVE's `require` searches the game's own folder. It leaves the working directory alone, as LÖVE does.

## Errors show LÖVE's error screen

When game code raises, Lota does what LÖVE's `love.errorhandler` does (`boot.lua` and `callbacks.lua`). It shows LÖVE's error screen in the game's window, with the error and a Ruby backtrace where LÖVE shows a Lua traceback. A game may define `Lota.errorhandler` to replace it, as a LÖVE game may define `love.errorhandler`.

## Where a game saves

LÖVE keeps a game's saved files in the system's application data folder, under the game's identity (`t.identity`). When the game runs through the `love` program rather than fused into an app of its own, LÖVE adds a folder named after itself (`Filesystem.cpp:608-611`, `Filesystem.h:40`).

- A fused game saves exactly where LÖVE's fused game does, so a player finds the same folder for either. `lota fuse` puts the game in a folder named for its identity, so a game without `t.identity` does not save under Fledge's `app` folder name ([packaging.md](packaging.md)).
- Under the `lota` program, Lota's counterpart of the `love` program, the added folder is `Lota`, and `lota` on Linux, lowercase as LÖVE's `love` is there. It isn't named after LÖVE, so that no player takes Lota for the work of the LÖVE Development Team, which it is independent of. `ext/lota/engine/appdata_folder.h` sets it without changing LÖVE's files.
- Under the macOS App Sandbox a game saves in its container, `~/Library/Containers/IDENTIFIER/Data/Library/Application Support/<identity>`, as a sandboxed LÖVE game does.

## Restarting

`Lota::Event.restart` queues LÖVE's quit message with `"restart"` first. LÖVE then runs the game again in the same program, with the same arguments, and passes the value on as `love.restart` (`src/love.cpp`, `runlove` and `main`). Ruby cannot close the world a game defined, as `lua_close` closes a Lua state: its classes, constants, and threads stay. Lota restarts in every case LÖVE does, fused games included, as the maintainer settled on 2026-11-07. It restarts in the same process, as LÖVE does, on every platform.

`Lota::Boot#call` runs the game again, as `love.cpp`'s `main` runs `runlove` again, and the process keeps its id on every system. Between two runs:

1. The exit procs the game registered run, the last one first. Ruby runs exit procs only as a process ends, so while a game runs, a module prepended to `Kernel` catches the main Ractor's `at_exit`.
2. What the game defined is taken away. Before the first run Lota records the constants of `Object` and `Lota`, the top-level methods, `Lota`'s own methods and instance variables, the instance variables of Lota's other modules, and the global variables. After a run it puts `Lota`'s methods and instance variables back as they were. It removes each new constant and top-level method that a file in the game's folder defined, and each instance variable the game added to another of Lota's modules. It sets each new global variable to `nil`, and forgets the game's files, so `require` loads them again.
3. The collector runs, and the engine closes as `lua_close` closes LÖVE's (`Lota::Native.close_modules`). Every engine object the main Ractor's wrappers hold is released, and such a wrapper then answers as a released object does. The modules are let go in the opposite order to `boot.lua`'s, the filesystem last. A module something else holds goes when that lets go, as graphics goes with the window.
4. The next run reads the value as `Lota.restart`. It crosses in memory, as the event queue carries it.

On iOS, `Lota::Boot` restarts however a run ends, since `love.cpp`'s `main` never lets an iOS app end itself (lines 322-327). The host then gets no exit status to log, so `Boot` prints a line that gives it, and the phone checks and the iOS kit's launches read that line.

A thread that is still running keeps its own objects, and keeps the thread module and its named channels open, as a running LÖVE thread's Lua state keeps `love.thread`.

A game's files are not loaded into a module that is dropped (`Kernel#load` with a module). In such a file `module Lota` and `class String` open new modules inside it, so callbacks and changes to built-in classes are lost, and `require` ignores it.

Nor does a game run inside a `Ruby::Box` dropped on restart. Ruby, through 4.1.0-preview1, never frees a dropped box that defined a named class or module, and every Lota box defines `Lota`, so each restart would leave a copy of the engine behind, with its audio devices and threads ([research note](../research/2026-11-12-ruby-box.md)). A box becomes worth trying again once a Ruby release frees one.

LÖVE's next run finds a fresh Lua state. Lota's finds what the game changed outside its own files:

- a change to a built-in class, or to any class or module the game did not define, a method added to `Lota::Graphics` among them;
- a constant added inside a namespace other than `Object` and `Lota`;
- a gem or a part of Ruby's standard library the game loaded, which `require` does not load again;
- the name of a global variable, though its value is `nil`;
- the globals Ruby's `English` library adds, and any other global that cannot be set to `nil`.

A restart in the process is also the only one that works everywhere. A phone cannot restart a game by `exec`: iOS lets no app run a program, and Android stops running as the app a process that replaces itself. Under the App Sandbox on macOS 15, the new image dies with `SIGTRAP` as it asks for a sandbox the process already has. CI's phone check restarts a game in its process on the Android emulator and the iOS Simulator, and its Fuse workflow checks that a sandboxed app does so on macOS 15.
