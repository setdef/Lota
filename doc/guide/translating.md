<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Translating LÖVE Code

LÖVE's tutorials, wiki, and example games are written in Lua. Lota keeps LÖVE's modules, classes, and functions, and renames them by fixed rules, so you can turn any line of a tutorial into Ruby without guessing. This page gives you those rules, then the places where Ruby and Lua differ enough that a translation needs more than a new name.

Look up what a function does on [LÖVE's wiki](https://love2d.org/wiki/Main_Page), under its LÖVE name. Look up its Ruby name in [Lota's reference](https://lota.setdef.com/docs/), whose entries name the LÖVE functions that they translate. When a rule here is not enough, the full list, with the reasons behind each, is in [translation.md](../contributors/design/translation.md).

If you're new to both LÖVE and Lota, [make a first game](first-game.md) before you translate one.

## A small game, translated

Here is a LÖVE game, a square that the right arrow key moves, until Escape ends the game:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```lua
-- main.lua
function love.load()
  x = 100
end

function love.update(dt)
  if love.keyboard.isDown("right") then
    x = x + 200 * dt
  end
end

function love.draw()
  love.graphics.setColor(1, 0.5, 0)
  love.graphics.rectangle("fill", x, 200, 50, 50)
end

function love.keypressed(key)
  if key == "escape" then
    love.event.quit()
  end
end
```
<!-- SPDX-SnippetEnd -->

And here it is in Lota:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
def Lota.load
  @x = 100
end

def Lota.update(dt)
  @x += 200 * dt if Lota::Keyboard.down?(:right)
end

def Lota.draw
  Lota::Graphics.color = 1, 0.5, 0
  Lota::Graphics.rectangle(:fill, @x, 200, 50, 50)
end

def Lota.keypressed(key)
  Lota::Event.quit if key == :escape
end
```
<!-- SPDX-SnippetEnd -->

Three things change over and over: `love.keyboard` becomes `Lota::Keyboard`, `isDown` becomes `down?`, and a string that is a name, such as `"right"`, becomes a Symbol. Lua's global `x` becomes `@x`, an instance variable of `Lota`, which every callback can read.

## The rules

Apply every rule that fits, in any order: `getDPIScale` drops `get` and becomes `dpi_scale`.

### Names

| Rule | LÖVE (Lua) | Lota (Ruby) |
| --- | --- | --- |
| Modules keep their names. | `love.graphics` | `Lota::Graphics` |
| Getters drop `get`. | `love.graphics.getDimensions()` | `Lota::Graphics.dimensions` |
| Setters become writers. | `love.window.setTitle("Game")` | `Lota::Window.title = "Game"` |
| A setter of several values takes them all after `=`. | `love.mouse.setPosition(x, y)` | `Lota::Mouse.position = x, y` |
| Predicates drop `is`, `has`, or `are`, and gain `?`. | `love.mouse.isDown(1)`, `love.window.hasFocus()` | `Lota::Mouse.down?(1)`, `Lota::Window.focus?` |
| Every other name becomes snake_case, and a method call takes a dot. | `body:applyForce(fx, fy)` | `body.apply_force(fx, fy)` |
| An acronym, or a word cut to one letter, is one word. | `love.window.getVSync()` | `Lota::Window.vsync` |
| Digits stay with the word before them. | `transform:isAffine2DTransform()` | `transform.affine2d_transform?` |
| A string LÖVE uses as a name becomes a Symbol, spelled as LÖVE spells it. | `love.graphics.rectangle("fill", x, y, w, h)` | `Lota::Graphics.rectangle(:fill, x, y, w, h)` |

Callbacks keep their names, so `function love.update(dt)` becomes `def Lota.update(dt)`. A Lua metamethod takes Ruby's name for it: `__mul` is `*`, `__eq` is `==`, and `__tostring` is `to_s`. Key names are Symbols too, `:escape` and `:space`, and since LÖVE 12 takes any UTF-8 character as a key, so does Lota. Enum Symbols keep LÖVE's spelling, even where it is not snake_case: `:DXT1`, `:ETC2rgb`.

### Making objects

| Rule | LÖVE (Lua) | Lota (Ruby) |
| --- | --- | --- |
| A module's `new` function becomes a class's constructor. | `love.graphics.newSpriteBatch(img, 1000)` | `Lota::Graphics::SpriteBatch.new(img, 1000)` |
| A class sits in the module of the folder LÖVE keeps it in. | `love.image.newImageData(w, h)` | `Lota::Image::ImageData.new(w, h)` |
| An object's own `new` methods stay methods. | `texture:newImageData()` | `texture.new_image_data` |
| A `new` function that makes several objects stays a method. | `body, shape = love.physics.newCircleBody(world, "dynamic", x, y, r)` | `body, shape = Lota::Physics.new_circle_body(world, :dynamic, x, y, r)` |
| A `new` function for a type of another name gets a module whose `new` makes it. | `love.graphics.newCanvas(w, h)` | `Lota::Graphics::Canvas.new(w, h)`, a `Texture` |
| `clone` keeps its name, and `dup` makes the same copy. | `source:clone()` | `source.clone` |

A canvas, an image, a cube texture, and a texture view are all LÖVE's Texture, so `Lota::Graphics::Canvas.new`, `Image.new`, `CubeTexture.new`, and `TextureView.new` all return a `Lota::Graphics::Texture`. Each of those modules answers `===` by asking LÖVE, so `Canvas === texture` is `texture.canvas?`, and a `case` statement still sorts textures. Where LÖVE cannot tell what made an object, the module matches every object of its class: `Image === texture` is true of every Texture. A Buffer is LÖVE's GraphicsBuffer, so `Lota::Graphics::Buffer.new` returns a `Lota::Graphics::GraphicsBuffer`. Where a module and a class would share a full name, they are one: `Lota::Data` holds `love.data`'s functions and is also the class every Data inherits from.

### Results

| Rule | LÖVE (Lua) | Lota (Ruby) |
| --- | --- | --- |
| A function that can return several values always returns an Array. | `x, y = love.mouse.getPosition()` | `x, y = Lota::Mouse.position` |
| A setter that returns a result stays a `set_` method. | `ok = love.window.setFullscreen(true)` | `ok = Lota::Window.set_fullscreen(true)` |
| A setter whose first value can be a Data stays a `set_` method. | `mesh:setVertices(vertices)` | `mesh.set_vertices(vertices)` |
| A record LÖVE returns becomes a frozen `Data` object. | `love.filesystem.getInfo(f).size` | `Lota::Filesystem.info(f).size` |
| A table LÖVE fills in for you to reuse is dropped, since Lota returns a frozen record that nothing can fill in. | `love.graphics.getStats(stats)` | `Lota::Graphics.stats` |
| A Lua iterator becomes an Enumerator, which also takes a block. | `for n, a, b in love.event.poll() do` | `Lota::Event.poll.each { \|name, *args\| ... }` |

### Arguments and blocks

| Rule | LÖVE (Lua) | Lota (Ruby) |
| --- | --- | --- |
| A table of options becomes keywords. | `love.window.setMode(800, 600, {resizable = true})` | `Lota::Window.set_mode(800, 600, resizable: true)` |
| A pair of calls that opens and closes within a frame also has a block form. | `love.graphics.push()` ... `love.graphics.pop()` | `Lota::Graphics.push { ... }` |
| A block form of an opening call runs the block only if opening succeeds. | `if file:open("r") then ... file:close() end` | `file.open(:r) { ... }` |
| A function argument becomes a block. | `texture:renderTo(function() ... end)` | `texture.render_to { ... }` |
| A function LÖVE keeps for later can be anything that answers `call`. | `world:setContactFilter(f)` | `world.contact_filter = f` |
| A setter that keeps a function stays a writer. | `world:setCallbacks(b, e, pre, post)` | `world.callbacks = b, e, pre, post` |
| A number works as text, and text that reads as a number works as one, wherever Lua converts them. | `love.graphics.print(score, "10", 10)` | `Lota::Graphics.print(score, "10", 10)` |
| An argument past the ones a method reads raises `ArgumentError`. | `love.timer.sleep(1, 2)` ignores the 2 | `Lota::Timer.sleep(1, 2)` raises |
| A loaded Lua chunk becomes a Proc, and its `...` is its `ARGV`. | `chunk = love.filesystem.load("level.lua")` | `chunk = Lota::Filesystem.load("level.rb").first` |

## Where Ruby and Lua differ

The rules settle names. A few things LÖVE code does rest on how Lua works, and they need a word of their own.

### Callbacks are methods

Where a LÖVE game defines `function love.update(dt)`, a Lota game defines `def Lota.update(dt)`. A callback is an ordinary method, so the rest of what LÖVE code does with callbacks works too: `if love.update then` becomes `if Lota.respond_to?(:update)`, a `return` inside a callback is a `return` inside the method, and saving and wrapping `love.update` becomes prepending a module to `Lota.singleton_class` and calling `super`.

`lota` works anywhere as another name for `Lota`, so `lota.graphics.rectangle(...)` and `def lota.update(dt)` read as a tutorial's `love.graphics` and `function love.update(dt)` do.

Lua passes a function every argument and ignores the ones it does not name. Lota does the same: a callback receives as many of LÖVE's arguments as it declares, so `def Lota.keypressed(key)` gets the key alone. A required parameter beyond LÖVE's arguments receives `nil`, as in Lua, and an optional one keeps its default.

### Settings keep LÖVE's spelling

`conf.rb`'s settings keep LÖVE's names, which run lowercase words together: `t.window.fullscreentype`, `t.window.minwidth`. A setting LÖVE does not know is accepted and ignored, and a setting never set reads as `nil`, as a missing key does in Lua. With `t.modules.timer = false`, `lota.timer` is `nil`, as `love.timer` is.

A game whose `t.version` names a version of LÖVE that Lota's engine is not compatible with gets LÖVE's compatibility warning, printed and shown in a dialog before the window opens.

### Arguments are counted

LÖVE ignores an argument past the ones a function reads. A Lota method raises `ArgumentError` for it, writers included, so you learn of a call that you translated with one too many:

```ruby
Lota::Graphics.color = 1, 0.5, 0, 1   # red, green, blue, and alpha

# Wrong: raises ArgumentError, "wrong number of arguments (given 5, expected 3..4)"
Lota::Graphics.color = 1, 0.5, 0, 1, 255
```

Where LÖVE takes an argument or `nil` for none, Lota takes the `nil` too, even where the argument is a table of settings that Lota takes as keywords: `Lota::Window.set_mode(800, 600, nil)` is `Lota::Window.set_mode(800, 600)`. The same goes for a number that LÖVE has a default for: `Lota::Physics::World.new(nil, 9.81 * 64)` has no gravity along x, as `love.physics.newWorld(nil, 9.81 * 64)` has none.

A method with several forms raises for an argument that only another form reads, even a `nil`. `Lota::Graphics.draw(ship, transform, 10)` raises, since the Transform places the ship, and so does `Lota::Graphics::Font.new("pixel.ttf", hinting: :mono)`, since LÖVE reads a font file's settings only after a size.

`texture:renderTo(draw, player)` hands `player` on to `draw`. `texture.render_to` takes a block instead, which sees the variables around it, so write `texture.render_to { draw(player) }`.

A few of LÖVE's functions do something else when they're called with fewer arguments, and there a `nil` that you write counts as one. `Lota::Audio.stop` stops every Source, and `Lota::Audio.stop(@music)` raises `TypeError` when `@music` is `nil`, rather than silence the game. In the same way, `Lota::Graphics.color_mask = true` sets every channel, and `Lota::Graphics.color_mask = true, nil, nil, nil` raises `TypeError`.

### Several results come back as one Array

Where a Lua function returns several values, the Ruby method returns an Array of all of them, on success and on failure alike. Destructure it as you would in Lua. Where Lua code tests only the first result, take `.first`, because an Array is always true in Ruby, even `[false]` or `[nil, message]`:

```ruby
contents, size = Lota::Filesystem.read("save.dat")
contents, message = Lota::Filesystem.read("missing.dat")   # contents is nil
saved = Lota::Filesystem.write("save.dat", data).first      # if love.filesystem.write(...) then
```

Ruby will not warn you that `if Lota::Mouse.position` is always true, so Lota ships a RuboCop cop that does. RuboCop can't find it by name, since it is inside the app that the gem `lota` holds. So install Lota [with the Ruby that installs your game's gems](../../README.md#gems-tests-and-irb), put `gem "rubocop"` in your game's `Gemfile`, and have `gem` print where the cop is:

```console
$ gem contents lota | grep lota/rubocop.rb
```

In PowerShell, write `findstr` for `grep`. Then give RuboCop the path it prints:

```sh
bundle exec rubocop --require PATH
```

`Lota/RuleFourCondition` is then on by default. It flags a module function that returns several values when it is used directly as a condition: the test of `if`, `unless`, `while`, `until`, or a ternary, an operand of `&&` or `||` that decides one, or the operand of `!`. It knows the module functions called on a Lota module, `Lota::Mouse.position`, or through `lota`, `lota.mouse.position`. RuboCop reads source without running it and cannot know what type a variable holds, so the cop never flags an instance method, such as `source.position`, or a module function called through a variable. Lota's `rake bindings:generate` writes the list of functions from the translation rules, so the cop follows them.

### Records are frozen Data

A table LÖVE returns as a record is a frozen `Data` object with LÖVE's field names: `Lota::Filesystem.info("save.dat")&.size` is the file's size, or `nil` when there is no such file. A record also answers `[]` with a field's name, as a Lua table answers brackets, so `Lota::Graphics.texture_types["2d"]` reads the one field no Ruby method can be named.

A table of options becomes keywords: `Lota::Graphics.set_canvas(mask, stencil: true)` translates `love.graphics.setCanvas({mask, stencil = true})`, and `Lota::Graphics.canvas = mask` is the plain form.

### Functions LÖVE keeps for later

A function LÖVE keeps to call later takes a block, or any object that answers `call`, as Ruby's `Signal.trap` does. `Lota::Graphics.capture_screenshot { |image_data| ... }` receives the next frame the window shows.

A physics World takes four contact callbacks, more than a method's one block, so it takes them as a writer: `world.callbacks = begin_contact, end_contact, pre_solve, post_solve`, each anything that answers `call`, or `nil`. `world.contact_filter = ->(a, b) { ... }` decides which Shapes collide. Each receives only as many arguments as it declares, as your callbacks do.

A pair's block form is the Lua that tests the first call before it makes the second. `file.open(:r) { |f| f.read.first }` is `if file:open("r") then ... file:close() end`: when the file opens, the block gets it, the file closes when the block ends, even on an error, and the block's value comes back. When the file does not open, the block does not run, and you get what `file.open(:r)` returns, such as `[nil, message]`. Pairs that run across frames, such as a Source's `play` and `stop`, have no block form.

`love.filesystem.load` loads a file of Lua as a function; `Lota::Filesystem.load("level.rb")` loads a file of Ruby as a Proc, in an Array. It reads the file where LÖVE's filesystem finds it, including the save folder and mounted archives, which `require` does not search. A syntax error raises at once, and the code runs, at the top level, each time you call the Proc, with the Proc's arguments as its `ARGV`.

### Threads are Ractors

`love.thread.newThread(code)` is `Lota::Thread::Thread.new(code)`, and `thread.start(...)` runs the code in a Ruby Ractor of its own, as LÖVE runs it in a Lua state of its own. The code is a file of the game's or a String of Ruby, with what `start` was given in its `ARGV`, where Lua's chunk reads `...`. Every module is open in it, so it needs nothing like Lua's `require("love.timer")`. A local function in the thread's Lua becomes a lambda, and `channel:performAtomic(f, "ping")` becomes `channel.perform_atomic("ping", &f)`.

Threads talk through Channels, as in LÖVE: `love.thread.getChannel("results")` is `Lota::Thread.channel("results")`. A Channel keeps a copy of each message, and each `pop` hands back a fresh one you may change, as LÖVE hands back a new table: a String, an Array, or a Hash arrives unfrozen, and an Integer or a Symbol as itself. Every Lota object goes as itself, as LÖVE passes its objects, and reaches the popping thread as a wrapper of that thread's own, of the same object, so a `release` there ends only that thread's use of it. The Ruby values you set on an object, a Body's user data or a World's callbacks, stay with the thread that set them: another thread that reads them, or whose `World#update` would call them, raises `Ractor::IsolationError`, as in LÖVE they stay in the Lua state that set them. Ruby lets no other Ractor touch a value that Ractors do not share, and Lota refuses one they share, such as a frozen String, in the same way. A Proc raises `ArgumentError`, as LÖVE refuses a Lua function. A thread's code may use every module but `Lota::Graphics` and `Lota::Window`, which are `nil` through `lota.graphics` and `lota.window` there, as in LÖVE.

When a thread's code raises, Lota calls `Lota.threaderror(thread, error)`, as LÖVE calls `love.threaderror`, and the default raises the error in the game.

### Objects and their types

LÖVE's root types are classes: every engine object is a `Lota::Object`, and every Data, such as an ImageData, SoundData, FileData, or ByteData, is a `Lota::Data` too. `Lota::Data`'s class methods are `love.data`'s, so `Lota::Data.hash(:string, :md5, s)` is `love.data.hash`, while `Lota::Data.hash` with no arguments is Ruby's own `Object#hash`. In the same way, `Lota::Sensor.name(:accelerometer)` is `love.sensor.getName`, and `Lota::Sensor.name` is Ruby's `Module#name`.

Every engine object answers `object_type` with LÖVE's name for its type as a String, such as `"Texture"`, as LÖVE's `type` does. `type` is another name for it. `type_of?` is LÖVE's `typeOf`, and asks about the type and its parents: `texture.type_of?(:Drawable)` and `texture.type_of?("Object")` are both true. A Body, Shape, Joint, Source, or Cursor also has LÖVE's `getType`, which means something else there, so Lota names it `get_type` (`body.get_type` is `:dynamic`), with `set_type` beside it, and those classes have no `type` at all. A call meant for one then fails loudly instead of answering the other.

LÖVE's `__tostring` and `__eq` are `to_s` and `==`: `texture.to_s` is `"Texture: 0x0127c3a4f0"`, and two objects are `==` when they hold the same engine object. `release` is LÖVE's `release`: it returns `true` the first time, and after it any call that uses the object raises `RuntimeError` ("Cannot use object after it has been released."). As in LÖVE, the engine object is freed then if nothing else holds it, so a released File closes at once.

An engine object Lota hands back, as `Lota::Graphics.canvas` hands back the canvas you set or `world.bodies` the Bodies you made, is the same Ruby object you made, until you release it.

A Shader has LÖVE's `send`, which takes the place of Ruby's `Object#send` on a Shader: `glow.send("strength", 1.5)` sends a uniform. Use `__send__` for Ruby's.

A raw pointer, which LÖVE gives Lua from `Data:getPointer`, `Data:getFFIPointer`, and `love.window.getPointer`, is a `Fiddle::Pointer` to the same address, Ruby's own FFI where LuaJIT has its `ffi`: `data.ffi_pointer.to_str` reads a Data's bytes. Where LÖVE takes a raw pointer, so does Lota: `source.queue(pointer, offset, length, 44_100, 16, 1)` queues samples from memory, and `Lota::Event.push(:loaded, pointer)` queues an event with one. A thread takes none, since Fiddle works on the main thread alone: give `thread.start` or a Channel the Data itself, which arrives as the same object, and read it there with `data.string`. It is valid only while the Data or the window it points into lives, as in LÖVE. Lota does not depend on Fiddle, so add `gem "fiddle"` to your game's Gemfile to use them.

### Numbers

Lua has one kind of number, and Ruby has two. Numbers LÖVE's C++ holds as integers arrive as Integers, such as a mouse button, a joystick's button, or a resized window's size while graphics is open, and the rest arrive as Floats, such as positions and `dt`. Where LÖVE reads a whole number, such as a font's size, Lota takes a Float too and cuts it toward 0, as LuaJIT does: `Lota::Graphics::Font.new(12.5)` is a 12-pixel font.

Lua turns a number into text, and text into a number, when a LÖVE function asks for the other, and so does Lota. `Lota::Graphics.print(42, 10, 10)` prints 42, and `Lota::Graphics.print("Score", "10", 10)` prints at 10. A number reads as it does in LÖVE, which for a Float isn't how Ruby writes it:

```ruby
score = 10.0
Lota::Graphics.print(score, 10, 10)             # draws 10, as LÖVE does
Lota::Graphics.print("Score: #{score}", 10, 30) # draws Score: 10.0, since Ruby makes this String
```

Text works as a number when Lua reads it as one, such as `"10"`, `" 10 "`, and `"0x10"`. Other text raises `TypeError`: `Lota::Graphics.circle(:fill, "left", 10, 5)` says `bad argument to 'Lota::Graphics.circle' (number expected, got string)`.

Two kinds of function don't convert, as in LÖVE. Where text and a number mean different things, each keeps its meaning: `font.width("65")` measures the text 65, and `font.width(65)` the letter with that code, A. And the functions LÖVE writes in Lua, such as `Lota::Math.random` and `image_data.pixel`, take only numbers.

Some of LÖVE's functions are LuaJIT code rather than C++, such as `ImageData:getPixel` and `SoundData:getSample`. Lota translates that code and computes in double precision, as LuaJIT does, so `image_data.pixel(x, y)` and `sound.sample(0)` return what LÖVE returns.

Physics distances are in pixels, divided by `Lota::Physics.meter`, which is 30 by default, as in LÖVE.

### Errors name Ruby's methods

LÖVE's error messages come through word for word, except that they name Lota's modules and methods: where LÖVE says `love.window.setTitle`, Lota says `Lota::Window.title=`.

### Deprecated names

A setting or function LÖVE 12 has deprecated, such as `t.window.highdpi` or `love.graphics.newText`, works as it does in LÖVE. Unless the game is fused, its first use prints LÖVE's notice of what replaced it, such as this one for `Lota::Event.wait`:

```
Lota - Warning: /home/you/my_game/main.rb:3: Using deprecated function Lota::Event.wait (replaced by waitTimeout parameter in Lota::Event.pump)
```

The notice has Lota's names for modules and functions, and keeps LÖVE's names for parameters, such as `waitTimeout`.
