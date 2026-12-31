<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# What Differs on a Phone

A Lota game on a phone or tablet runs on the same engine as on a desktop, and calls the same methods. This page lists what the system around it does differently. To build a game for a phone, see [the iOS kit](ios-kit.md) or [building it by hand](phones.md).

## Which phones

| System | Needs |
| --- | --- |
| iPhone and iPad | iOS or iPadOS 15 or later |
| Android phones and tablets | Android 14 or later |

An older phone doesn't install the app. Find out what your players have before you promise them a build.

Support for phones and tablets is experimental: what this page describes can change from one release to the next.

## The screen

SDL turns the screen to suit the game's window. A window wider than it is tall, such as the default 800 by 600, puts a phone in landscape, and one taller than it is wide puts it in portrait. Either way, the window takes the whole screen, at the size that the phone gives it. Read `Lota::Graphics.dimensions` rather than assume the size that `conf.rb` asked for, and lay the game out again in `Lota.resize`.

| Setting | Effect |
| --- | --- |
| `t.highdpi = true` | The game draws at the screen's own pixels. Without it, as in LÖVE, it draws at 1x. |
| `t.window.usedpiscale = true`, the default | Sizes, positions, and touches count in points. An iPhone 17 Pro in portrait is 402 by 874, at a DPI scale of 3. |
| `t.window.usedpiscale = false` | They count in pixels, and `Lota::Graphics.dimensions` equals `pixel_dimensions`. |
| `t.window.fullscreen = true` | On iPhone and iPad, the status bar is hidden. It's hidden for a borderless window too. Otherwise iOS may show it over the game's top edge. |

`Lota::Window.safe_area` returns the part of the window that no notch or rounded corner covers, in the same units.

## Touch, buttons, and sensors

- **A touch** calls `Lota.touchpressed`, and `Lota.mousepressed` too, with `istouch` as `true`. A game that has both skips the second, or a tap counts twice.
- **Android's Back** calls `Lota.keypressed(:escape, :acback)`, and then SDL closes the app: the game gets `Lota.quit`, as on a desktop whose window closes. [Decide what Back does](phones.md#decide-what-back-does) shows how to handle it yourself.
- **The accelerometer** isn't a joystick, as it was in LÖVE 11. Read it through `Lota::Sensor`.

## Quitting and restarting

`Lota::Event.restart` runs the game again in the app's process, with `Lota.restart` holding the value, as on a desktop.

On iPhone and iPad, a game that quits starts again from the beginning, since LÖVE never lets an iOS app end itself. That covers `Lota::Event.quit`, leaving the error screen, and a game that couldn't start. `Lota.restart` then holds the quit's second value, or `nil`, and the app's log has the status, as in `Lota: the game quit with status 0, so it starts again, as a LÖVE game does on iOS.`

On Android, a game that quits closes its app.

## Sound and the silent switch

On iPhone and iPad, a game plays with the silent switch on, and its sound mixes with other apps'. Set `t.audio.mixwithsystem` to `false` to stop other apps' sound instead. `Lota::Audio.set_mix_with_system` makes the same choice while the game runs.

To have the silent switch mute your game, choose a category for the app's sound. In the iOS kit, that's the input `audio_category`. In a project that you build by hand, it's `LotaAudioSessionCategory` in the `Host/Info.plist` of [a host of your own](phones.md#change-what-starts-the-app).

| `audio_category` | `LotaAudioSessionCategory` | The silent switch | Other apps' sound |
|---|---|---|---|
| empty | empty | plays through | mixes, or stops with `mixwithsystem = false` |
| `ambient` | `ambient` | mutes | mixes |
| `solo-ambient` or `default` | `soloAmbient` | mutes | stops |
| `playback` | `playback` | plays through | stops |

A category you choose wins over `t.audio.mixwithsystem`, each time the game starts or restarts. A call to `Lota::Audio.set_mix_with_system` while the game runs changes the category to `playback`, as in LÖVE, until the next start.

## Sound files

iPhones and iPads also play AIFF, and AAC in an `.m4a` file. Android and the desktops don't. For a game that runs on more than iOS, use WAV, Ogg Vorbis, FLAC, MP3, or a tracker module, which Lota plays everywhere.

## Speed

Ruby runs on an iPhone or iPad without a just-in-time compiler, since iOS gives an app no memory that it may write code into and run. On Android, an app can turn YJIT on, as [the project's `main.rb`](phones.md#lay-out-the-project) does. Either way, a phone's processor is slower than a desktop's, and each call into the engine costs several times as much. [Performance](performance.md#draw-calls-on-an-iphone) has numbers for an iPhone.

## Known problems

**A thin column at the right edge has the wrong color,** on an iPhone 12 mini or 13 mini in landscape. Their display scale isn't a whole number, and at such a scale LÖVE's Metal renderer makes the stencil, depth, and antialiasing buffers narrower than the screen. If your game uses none of the three, turn them off:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# conf.rb
def Lota.conf(t)
  t.window.stencil = false
  t.window.depth = false
  t.window.msaa = 0
end
```
<!-- SPDX-SnippetEnd -->
