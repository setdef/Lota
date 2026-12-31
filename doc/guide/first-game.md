<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Your First Game

In this tutorial we'll build a small game, Star Catcher, and turn it into an app that you can give to a friend. Stars fall, and the player slides a basket under them. Miss one, and the game is over.

It helps to know a little Ruby: methods, variables, and `if`. You don't need to know anything about games. We'll have something on the screen after the first step, and a game to play halfway through.

Before we start, install Lota, as [the README](../../README.md#installation) shows, or [on Windows](windows.md) with its own guide. Then check it in a terminal:

```sh
lota --version
```

It prints `Lota` and a version number. If your terminal can't find `lota`, go back to the installation before you go on.

## Open a window

Make a folder named `star-catcher`. In it, make a file named `main.rb`, with this in it:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
def Lota.draw
  Lota::Graphics.rectangle(:fill, 350, 560, 100, 20)
end
```
<!-- SPDX-SnippetEnd -->

In your terminal, go to the folder that `star-catcher` is in, and run the game:

```sh
lota star-catcher
```

A black window opens, with a white bar near the bottom: our basket. Close the window to end the game.

Notice that we never called `Lota.draw`. Lota calls it, many times a second, and each call draws the whole picture again. A method that Lota calls like this is a *callback*.

The numbers say where the basket goes. The window is 800 wide and 600 high, and both count from its top left corner. So `350, 560` is 350 from the left edge and 560 from the top. `100, 20` is the basket's width and height. Change `350` to `0`, and run the game again. The basket is in the corner. Put `350` back.

## Move the basket

A basket that moves can't always be at 350, so we need a variable for its place. Change `main.rb` to this. The lines that end in `# new` are the ones that changed:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
def Lota.load                                                 # new
  @basket = 350                                               # new
end                                                           # new

def Lota.update(dt)                                           # new
  @basket -= 500 * dt if Lota::Keyboard.down?(:left)          # new
  @basket += 500 * dt if Lota::Keyboard.down?(:right)         # new
  @basket = @basket.clamp(0, 700)                             # new
end                                                           # new

def Lota.draw
  Lota::Graphics.rectangle(:fill, @basket, 560, 100, 20)      # new
end
```
<!-- SPDX-SnippetEnd -->

Run it with `lota star-catcher` again, and hold the left and right arrow keys. The basket slides, and stops at each edge.

We have two more callbacks. Lota calls `Lota.load` once, when the game starts, and `Lota.update` before each `Lota.draw`. It gives `update` the time since the last call, in seconds, as `dt`. So `500 * dt` moves the basket 500 pixels a second, on a slow computer and on a fast one.

What do you think happens with `1500` in place of both `500`s? Try it, and then keep the speed that you like.

## Read an error

Every game breaks while it's being made, so let's break this one on purpose. In `Lota.update`, take the question mark out of `down?(:left)`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
  # Wrong on purpose: the method's name is down?, with a question mark.
  @basket -= 500 * dt if Lota::Keyboard.down(:left)
```
<!-- SPDX-SnippetEnd -->

Run the game. The window turns blue, and says:

```text
Error

/home/you/star-catcher/main.rb:7:in 'Lota.update':
undefined method 'down' for module Lota::Keyboard (NoMethodError)
Did you mean?  down?
```

You'll see this screen often while you make games, and it's there to help. It starts with the file, the number of the line, and the method that the line is in. Then it says what Ruby couldn't do, and here it even guesses what we meant. Under that is a long list called "Traceback", which you can leave alone for now.

Press Escape to close the window, put the question mark back, and check that the basket moves again.

## Drop a star

A star has a place too, and it falls. Add the star to `Lota.load`, `Lota.update`, and `Lota.draw`, and add the method `drop_star`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
def drop_star                                                 # new
  @star_x = rand(20..780)                                     # new
  @star_y = 0                                                 # new
end                                                           # new

def Lota.load
  @basket = 350
  drop_star                                                   # new
end

def Lota.update(dt)
  @basket -= 500 * dt if Lota::Keyboard.down?(:left)
  @basket += 500 * dt if Lota::Keyboard.down?(:right)
  @basket = @basket.clamp(0, 700)

  @star_y += 300 * dt                                         # new
  drop_star if @star_y > 600                                  # new
end

def Lota.draw
  Lota::Graphics.rectangle(:fill, @basket, 560, 100, 20)
  Lota::Graphics.circle(:fill, @star_x, @star_y, 10)          # new
end
```
<!-- SPDX-SnippetEnd -->

Run it. A star falls from the top, and when it leaves the bottom of the window, another falls from somewhere else. The star goes right through the basket, though. Nothing in our game says that the two can meet.

## Catch it

The star reaches the basket's height at 560. At that moment, it's either between the basket's left edge and its right edge, or we missed it. Let's count each catch, make each star faster than the last, and end the game at the first miss:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
def drop_star
  @star_x = rand(20..780)
  @star_y = 0
end

def Lota.load
  @basket = 350
  @score = 0                                                  # new
  @over = false                                               # new
  drop_star
end

def Lota.update(dt)
  return if @over                                             # new

  @basket -= 500 * dt if Lota::Keyboard.down?(:left)
  @basket += 500 * dt if Lota::Keyboard.down?(:right)
  @basket = @basket.clamp(0, 700)

  @star_y += (300 + (20 * @score)) * dt                       # new
  return if @star_y < 560                                     # new

  if @star_x.between?(@basket, @basket + 100)                 # new
    @score += 1                                               # new
    drop_star                                                 # new
  else                                                        # new
    @over = true                                              # new
  end                                                         # new
end

def Lota.draw
  Lota::Graphics.rectangle(:fill, @basket, 560, 100, 20)
  Lota::Graphics.circle(:fill, @star_x, @star_y, 10)
  Lota::Graphics.print("Score: #{@score}", 10, 10)            # new
  Lota::Graphics.print("Missed! Press space to play again.", 300, 280) if @over # new
end
```
<!-- SPDX-SnippetEnd -->

Now we have a game. Play it, and miss a star. The star stops, and the words appear.

They promise something that doesn't work yet, though: press the space bar, and nothing happens.

## Play again

`Lota::Keyboard.down?` tells us whether a key is held right now, which suits a basket that slides. For something that should happen once for each press, Lota has another callback, `Lota.keypressed`. Add this to the end of `main.rb`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
def Lota.keypressed(key)
  Lota.load if key == :space && @over
  Lota::Event.quit if key == :escape
end
```
<!-- SPDX-SnippetEnd -->

Run the game, miss a star, and press the space bar. `Lota.load` sets everything back to how it was at the start, so the game starts again. Escape now closes the game.

## Give it colors

Two more changes, both in methods that we have. At the end of `Lota.load`, set the color of the sky, and make a larger font:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
  Lota::Graphics.background_color = 0.05, 0.05, 0.2
  Lota::Graphics.font = Lota::Graphics::Font.new(24)
```
<!-- SPDX-SnippetEnd -->

Then set a color before each thing that `Lota.draw` draws. A color is an amount of red, green, and blue, each from 0 to 1, and it stays until we set the next one. Here is the whole game, with both changes. If yours does something else, compare it with this:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
def drop_star
  @star_x = rand(20..780)
  @star_y = 0
end

def Lota.load
  @basket = 350
  @score = 0
  @over = false
  drop_star
  Lota::Graphics.background_color = 0.05, 0.05, 0.2           # new
  Lota::Graphics.font = Lota::Graphics::Font.new(24)          # new
end

def Lota.update(dt)
  return if @over

  @basket -= 500 * dt if Lota::Keyboard.down?(:left)
  @basket += 500 * dt if Lota::Keyboard.down?(:right)
  @basket = @basket.clamp(0, 700)

  @star_y += (300 + (20 * @score)) * dt
  return if @star_y < 560

  if @star_x.between?(@basket, @basket + 100)
    @score += 1
    drop_star
  else
    @over = true
  end
end

def Lota.draw
  Lota::Graphics.color = 0.8, 0.5, 0.2                        # new
  Lota::Graphics.rectangle(:fill, @basket, 560, 100, 20)
  Lota::Graphics.color = 1, 0.9, 0.3                          # new
  Lota::Graphics.circle(:fill, @star_x, @star_y, 10)
  Lota::Graphics.color = 1, 1, 1                              # new
  Lota::Graphics.print("Score: #{@score}", 10, 10)
  Lota::Graphics.print("Missed! Press space to play again.", 200, 280) if @over
end

def Lota.keypressed(key)
  Lota.load if key == :space && @over
  Lota::Event.quit if key == :escape
end
```
<!-- SPDX-SnippetEnd -->

Run it once more: a yellow star, a brown basket, and a dark blue sky.

## Name the game

The window's title is still "Untitled". A game's settings go in a second file. In `star-catcher`, beside `main.rb`, make `conf.rb`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# conf.rb
def Lota.conf(t)
  t.window.title = "Star Catcher"
end
```
<!-- SPDX-SnippetEnd -->

Run the game, and look at the top of the window. Lota reads `conf.rb` before it opens the window.

## Turn it into an app

Your friend has no Ruby and no Lota, and shouldn't need either. The Lota Fuser makes a game into an app that has both inside it.

First, pack the game in one file. Open `star-catcher` in your file manager, select `main.rb` and `conf.rb`, and compress the two into a `.zip`:

- **On a Mac**, Control-click them, and choose Compress.
- **On Windows**, right-click them, and choose Compress to, and then ZIP File. In File Explorer's View menu, under Show, turn on File name extensions, so that you can see the `.zip`.
- **On Linux**, right-click them, and choose Compress, and then `.zip`.

Rename the `.zip` to `Star Catcher.lota`, and agree when your computer asks whether to change the extension.

> [!NOTE]
> Compress the two files, and not the folder that they're in. Lota looks for `main.rb` at the top of a `.lota`.

Next, download the fuser for your computer:

- **On a Mac:** [`Lota.Fuser-arm64-darwin.dmg`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-arm64-darwin.dmg). Open it, and drag Lota Fuser to Applications.
- **On Windows:** [`Lota.Fuser-x64-mingw-ucrt-setup.exe`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-x64-mingw-ucrt-setup.exe). Run it.
- **On Linux:** [`Lota.Fuser-x86_64-linux.tar.gz`](https://github.com/setdef/Lota/releases/latest/download/Lota.Fuser-x86_64-linux.tar.gz). Unpack it.

Open Lota Fuser. Your computer may warn you that it doesn't know who made it. [Opening an app that isn't signed](sharing.md#opening-an-app-that-isnt-signed) says how to go on.

A window opens that asks for a `.lota`. Drop `Star Catcher.lota` on it. The window says that it's making the app. When it's done, it says `Made Star Catcher.lota into an app:`, with the paths of what it made. They're beside your `.lota`.

Open the installer among them: the `.dmg` on a Mac, the `-setup.exe` on Windows, or the `.deb` on Linux. Install Star Catcher, and start it as you start any other app.

You've made a game, and an app of it. Send that installer to a friend who has the same kind of computer, and see how many stars they catch.

## Where to go next

Make it yours first: two stars at once, a smaller basket every ten catches, a sound for each catch. [Lota's reference](https://lota.setdef.com/docs/) lists everything that you can call. `Lota::Audio::Source` plays a sound.

Then:

- [Sharing a game](sharing.md) covers what we left out: an icon, a version, games with gems, and apps for the systems that you don't have.
- [Translating LÖVE code](translating.md) lets you follow any of the many tutorials for LÖVE, the engine that Lota runs on.
- [How Lota runs and ships a game](how-apps-work.md) explains what is in the app that you just made.
- [Testing a game](testing.md) shows how to check a game's rules without playing it.
