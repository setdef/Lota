<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Lota's Guides

Lota is a Ruby library for making 2D games. These guides are for the people who make them. Start where you are:

- **You've never used Lota:** build [your first game](first-game.md).
- **You know LÖVE, or have a LÖVE tutorial open:** read [Translating LÖVE code](translating.md).
- **Your game is done, and a friend is waiting:** go to [Sharing a game](sharing.md).

They don't teach Ruby itself. If it's new to you, [Ruby's own site](https://www.ruby-lang.org/en/documentation/) has places to begin.

## Learn

- [Your first game](first-game.md): we build a small game together, from an empty folder to an app that you can give away.

## Do something

- [Making a game on Windows](windows.md): set up a Windows computer, and install gems that compile.
- [Testing a game](testing.md): check its rules, the classes that call Lota, and the whole game.
- [Sharing a game](sharing.md): make an app that players install, with no terminal, with or without gems.
- [Making apps in CI](apps-in-ci.md): make and sign an app for every system from a tag, on GitHub Actions.
- [Building an iPhone and iPad kit in CI](ios-kit.md): get an Xcode project of your game from GitHub's Macs.
- [Building a game for iPhone, iPad, and Android](phones.md): build the projects by hand, and send them to the stores.

## Look something up

- [Lota's reference](https://lota.setdef.com/docs/): every class and method that a game can call.
- [Translating LÖVE code](translating.md): the rules that turn a LÖVE name into a Lota one, and where Ruby and Lua differ.
- [The command line](command-line.md): what `lota`, the fuser's program, and an app's program take.
- [Files and folders](files.md): what a `.lota` can hold, what the fuser writes, which systems run it, and where a game saves.
- [What differs on a phone](phone-behavior.md): the screen, touch, sound, and quitting.
- [The changelog](../../CHANGELOG.md): what each release changed.

## Understand

- [How Lota runs and ships a game](how-apps-work.md): why Lota has a Ruby in it, what an app is made of, and what its licenses ask of you.
- [Performance](performance.md): what a frame costs beside LÖVE's, and what to do when a game is slow.

## Get help

Ask, show what you've made, or tell us that Lota or one of these pages is wrong, on [Lota's forum](https://forum.setdef.com/c/lota).
