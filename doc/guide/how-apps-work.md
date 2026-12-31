<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# How Lota Runs and Ships a Game

You can make and share a game without reading this page. It's about what happens behind that: why Lota has a Ruby in it, why your game's gems need a certain Ruby, what your players get, and why each system needs an app of its own.

## One Ruby, from your first run to your players

Most gems run on whichever Ruby you have. Lota doesn't. The gem `lota` is an app, with a Ruby inside it, and `lota` runs your game on that one. Your Ruby installs the gem and starts it, and that's all it does.

The reason is your players. They have no Ruby, so an app has to bring one, and a game that was made on one Ruby and shipped on another can break in ways that only its players see. With Lota, the Ruby that you test on is the Ruby that they play on, down to the build.

LÖVE does the same with Lua. `love` has a Lua inside it, and a LÖVE game runs on that one, whatever Lua the computer has. You'd never need a second Lua, though, because a library written in Lua is a file that you copy into your game. A Ruby library is a gem, and it takes a Ruby to install one. That's where a second Ruby comes in.

## Why gems need a Ruby like Lota's

Some gems are only Ruby. Others have C code in them, compiled for one version of Ruby, and won't load in another. So a game's gems have to be installed for the Ruby that the game runs on.

Lota could have kept your gems in a folder of its own. Then you'd have to point Bundler at that folder for each game, one step more than `bundle install`. Instead, you install the same build of Ruby that Lota has, and use Bundler as in any other project. When you run `lota .`, Lota asks the `ruby` in your terminal where its gems are, and uses them if that Ruby is the same build. If it's another, Lota leaves its gems alone, and says so when your game asks for one.

It's a trade. A game with no gems is easier to start, since any Ruby will do. A game with gems takes one more installation, and in return the gems that you test with are the gems that your players get. [The README](../../README.md#gems-tests-and-irb) shows how to install that Ruby.

This also explains why `require "lota"` fails in `irb` or in a test. Lota isn't a library that your Ruby can load. It exists only in a game that it runs, so [testing a game](testing.md) means either testing plain Ruby or testing inside Lota.

## From a folder to an app

LÖVE developers make an app by joining a zipped game to a copy of LÖVE's program, which finds the game at its own end when it starts. They call it fusing.

A Lota app needs more than one file: a Ruby, its standard library, Lota's engine, and the game's gems. So the fuser doesn't join two files. It runs [Fledge](https://github.com/setdef/Fledge), which packs Ruby programs as apps, and the fuser holds what Fledge needs for a game without gems. That's why it makes one with no network, on a computer that has never had Ruby on it.

Your game goes into the app as plain files, the same ones that were in the `.lota`. Anyone who opens the app's folder can read them, as anyone can unzip a fused LÖVE game. Don't put a password or a key in a game.

A game that `lota` runs and its app aren't quite the same. The app saves in a folder of its own, so that a player's game doesn't mix with your test runs. It has only the gems outside every group, so your test library stays out. And on Windows it doesn't open a console, so what the game prints goes nowhere.

## Why each system needs its own app

An app contains programs for one system and one kind of processor: Ruby is one, and so is Lota's engine. A gem with C code and no build for a system is compiled on the computer that makes the app, for that computer. So a Mac makes Mac apps, and you can't get a Windows one out of it. That's what [CI](apps-in-ci.md) is for. It has a computer of each system.

A `.lota` has none of that in it. It's Ruby and pictures and sounds, so one file plays wherever Lota is. It's the easier thing to send to someone who has Lota, and no use to someone who doesn't. Lota never reads a `Gemfile` in a `.lota`, since a gem can be compiled code, which a file for every system can't hold.

## Unpacking a `.lota`

LÖVE reads a `.love` without unpacking it. Lota unpacks a `.lota` the first time that you play it, and plays the copy. Ruby loads code only from real files, and libraries often look for the files beside them, so a game that ran from inside a zip would behave differently from the same game in its folder. The cost is a moment on the first start, and some disk space that you can take back whenever you like.

That's also why Lota is strict about names in a `.lota`. A Mac can't keep `Ship.png` and `ship.png` apart in one folder, and Windows can't make a file named `aux.txt`. Lota could unpack what it can and hope, and your game would work for you and fail for a player. It refuses the file everywhere instead, so that you find out first.

## Restarting

`Lota::Event.restart` runs the game again in the same process, on every system, as LÖVE's does. LÖVE throws its Lua away and starts a fresh one. Ruby can't do that, so Lota takes away what your game's files defined and opens the engine again. Changes that a game made to things outside itself stay: a method that it added to `String`, for example, or a gem that it loaded. If a game behaves differently after a restart, look there first.

## Licenses

An app that you give to someone has other people's work in it, and each license asks something of you.

- **Lota** is under the [AGPL, version 3 or later](https://www.gnu.org/licenses/agpl-3.0.html). It asks you to offer the source of what you give people under the same license. If those terms don't suit your game, setdef sells [a commercial license](https://www.setdef.com/lota).
- **LÖVE's engine and the libraries under it** have their own licenses, most of which ask you to keep their notices. The fuser writes them into the app, in `NOTICES.txt`, so leave that file where it is. OpenAL Soft is under the LGPL, which lets a player replace it, so it's a separate file in the app, with its source beside it.
- **Ruby's** are in a second file, which Fledge writes.
- **Your gems** come with whatever license files their authors packed. `bundle licenses` lists what each one declares. If a gem's license asks you to keep its text, and the gem doesn't have the text in it, add it to your game yourself.

Which license fits your game is for you to decide, with a lawyer if money rests on it.
