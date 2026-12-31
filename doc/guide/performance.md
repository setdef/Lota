<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Performance

Lota runs LÖVE's own engine, so drawing, shaders, sound, and physics cost what they cost in LÖVE. What differs is the code around them. Your game runs as Ruby rather than as LuaJIT, and each call that it makes into the engine crosses from Ruby into C++. This page shows what that comes to, and what to do about it.

## What it means for your game

A game at 60 frames a second has 16.7 ms for each frame.

- **On a desktop, there's room.** FLASH-BLIP, a game with four full-screen shaders, takes 2.8 ms for its median frame in Lota, and 2.0 ms in LÖVE.
- **Calls into the engine are what costs,** and not your game's Ruby. FLASH-BLIP makes 1,707 calls in a frame. They take 1.63 ms, and its Ruby 0.05 ms.
- **A phone has less room.** On an iPhone 12 mini, one rectangle takes 1.5 microseconds, so 10,000 of them take 14.8 ms, nearly the whole frame.
- **Now and then a frame takes longer,** when Ruby compiles code or collects garbage. The longest of 900 frames on that desktop took 17.9 ms.

## When a game is slow

First, see how much your game draws in a frame. Put this last in `Lota.draw`:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
stats = Lota::Graphics.stats
drawn = stats.drawcalls + stats.drawcallsbatched
Lota::Graphics.print("#{Lota::Timer.fps} fps, #{drawn} things drawn", 10, 10)
```
<!-- SPDX-SnippetEnd -->

The sum counts what your game asked for, whether or not the engine sent several things to the graphics card at once.

Then make fewer calls:

- **Many sprites from one picture:** put them in a `Lota::Graphics::SpriteBatch` once, and draw the batch in one call. A map of tiles is the usual case.
- **Text that seldom changes:** keep it in a `Lota::Graphics::TextBatch`.
- **A background of many shapes:** draw it once into a `Lota::Graphics::Canvas`, and draw the canvas in each frame.
- **An image, a font, or a sound:** make it in `Lota.load`, and never in `Lota.update` or `Lota.draw`.

LÖVE's advice about speed holds here, since the engine is the same.

## A frame on a desktop

[FLASH-BLIP](https://github.com/plinkr/flash-blip) is a published LÖVE game. In each frame, it draws through four shaders, and it draws its text one rectangle a pixel, so it asks a lot of an engine. Here are 900 frames of it in LÖVE, and of [its Ruby translation](../../test/games/flash_blip) in Lota, in milliseconds:

| | Median | 99th percentile | Slowest |
| --- | --- | --- | --- |
| **The whole frame,** in Lota | 2.828 | 6.749 | 17.927 |
| **The whole frame,** in LÖVE | 2.034 | 2.157 | 7.613 |
| **The game's update and draw,** in Lota | 1.684 | 5.328 | 16.755 |
| **The game's update and draw,** in LÖVE | 0.141 | 0.455 | 6.468 |

The game's part takes 12 times as long in Lota. The whole frame takes 1.4 times as long, since the engine's part is the same in both. Most of a frame's 16.7 ms is left.

Nearly all of the difference is the crossing from Ruby into C++, 1,707 times in each frame. That's why the advice on this page is about making fewer calls, and not about writing faster Ruby.

These are from one run on 2026-11-21, on Linux, with an AMD Ryzen AI 9 HX 370 processor and its Radeon 890M graphics, on a preview of Ruby 4.1.0. There are no numbers for macOS or Windows.

## Slow frames

Two things make a frame take longer than the ones around it:

- **YJIT, Ruby's compiler,** turns a method into machine code after 30 calls, and that takes time. The slowest frame here came early, as the game first reached some of its code. `lota` turns YJIT on, and so do the apps that the fuser makes, because the frames after that are faster: without it, the game's part takes 2.099 ms.
- **Garbage collection** stops the game while Ruby frees objects. FLASH-BLIP makes 2,481 objects in a frame, and Ruby collected them 46 times in 900 frames. The longest took 5 ms. A game that makes fewer objects in `Lota.update` and `Lota.draw` has fewer pauses.

## Draw calls on an iPhone

Ruby can't compile code as it runs on an iPhone or iPad, since iOS doesn't let an app do that. These are from an iPhone 12 mini, with 10,000 rectangles in each frame:

| | A frame's rectangles | One rectangle |
| --- | --- | --- |
| `Lota::Graphics.rectangle` | 14.8 ms | 1,480 ns |
| `love.graphics.rectangle` | 6.5 ms | 648 ns |

And one call at a time, in nanoseconds:

| Call | Lota | LÖVE |
| --- | --- | --- |
| `width`, `love.graphics.getWidth` | 242 | 30 |
| `color`, `love.graphics.getColor` | 1,211 | 35 |
| `color = r, g, b, a`, `love.graphics.setColor` | 1,588 | 31 |
| `rectangle`, `love.graphics.rectangle` | 2,135 | 63 |

Setting a color costs about as much as drawing a rectangle, so draw everything of one color together. There are no numbers for Android phones.

## Measure it on your computer

On Linux, or on a Mac with Xcode, in a clone of Lota after `bin/setup`, this plays FLASH-BLIP in both engines and prints tables like these for your computer:

```sh
BENCH_SCENARIOS=flash_blip,flash_blip_native_calls bundle exec rake bench
```

[Benchmarking Lota](../contributors/benchmarks.md) has the full results, how they're measured, and how to measure an iPhone.
