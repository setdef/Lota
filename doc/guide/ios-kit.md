<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Building an iPhone and iPad Kit in CI

If your game is in a GitHub repository, Lota's workflow can build it for iPhone and iPad on GitHub's Macs. You get a zipped Xcode project, the kit. To run it on a device, you need a Mac with Xcode and an Apple ID, and neither Ruby, Lota, nor Fledge.

The kit is for iPhone and iPad only, and for games without gems: its app has Lota alone, whatever the game's `Gemfile` lists. For Android, for a game with gems, or to change how Lota itself is built, [build the project by hand](phones.md). Phone and tablet support is experimental. [What differs on a phone](phone-behavior.md) lists what your game meets there, and [the known problems](phone-behavior.md#known-problems).

## Call the workflow

Add this file to your game's repository. Name a [release of Lota](https://github.com/setdef/Lota/releases) by its tag in both `uses` and `lota_ref`. The two must match:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```yaml
# .github/workflows/ios-kit.yml in your game's repository
name: iOS kit

on:
  workflow_dispatch:
  push:
    tags: ["v*"]

permissions:
  contents: read
  actions: read

jobs:
  ios-kit:
    uses: setdef/Lota/.github/workflows/ios-kit.yml@v0.9.1
    with:
      lota_ref: v0.9.1
      game_repository: ${{ github.repository }}
      game_ref: ${{ github.sha }}
      display_name: "Sample Game"
      identifier: com.example.SampleGame
      icon: icons/icon-*.png
```
<!-- SPDX-SnippetEnd -->

Then push a tag, or start the workflow from the Actions tab. Your repository may be private, since your run's token checks the game out.

## Open the kit

When the run is green, download its `ios-kit` artifact from the run's page, or in a terminal:

```sh
gh run download RUN -R OWNER/NAME -n ios-kit
```

It has `APP_NAME-ios.zip`, `kit.json` (what the run made of your inputs), and `SHA256SUMS`.

1. On a Mac, unpack the zip by opening it in Finder, or with `ditto -x -k`. Other programs can lose its symbolic links, which its frameworks need.
2. Follow the `README.txt` inside. It takes you through adding your Apple ID to Xcode, choosing your team, setting the bundle identifier, pairing the device, and turning on Developer Mode.
3. Press Run.

The project is yours to brand, sign, and change. When something on the device refuses, see [If the device refuses the app](phones.md#if-the-device-refuses-the-app). To send the app to the App Store, see [For the App Store](phones.md#for-the-app-store).

## Have CI play the game

CI builds the kit, and then builds it again on a second Mac, for the Simulator and, unsigned, for devices. It runs your game in several iPhone and iPad Simulators, in portrait and in landscape, taps the screen, and turns it. It keeps screenshots and what the game printed.

A launch passes when the app doesn't crash, and its game quits with status 0 or is still running when the time is up. A title screen passes too. To have CI see more of your game, give the game a setting that makes it play itself and quit, and pass that in `smoke_env`, such as `smoke_env: SAMPLE_GAME_QUIT_AFTER=12`. [Testing a game](testing.md#the-whole-game-by-a-script) shows how to write such a setting.

A Simulator has no accelerometer and doesn't tell you how a touch feels. For that, the kit has questions for the person who holds the device: see `kit_questions`.

## Inputs

Only `lota_ref` and `game_repository` are required.

- **`lota_ref`** is the tag your `uses` line names.
- **`game_repository`** is the game's repository as `OWNER/NAME`, usually `${{ github.repository }}`.
- **`game_ref`** is a tag, branch, or commit; empty takes the default branch.
- **`game_path`** is the game's folder in the repository, the one with `main.rb`; `.` by default. The kit has each symbolic link in that folder as the file or folder it leads to, which may be anywhere in your repository. The workflow stops at a link that leads outside the repository, and at a link to a folder that the link is in, such as two folders that link to each other.
- **`display_name`** is the name under the icon. It may hold any text but line breaks, control characters such as tabs, U+FFFE, and U+FFFF. Empty takes the repository's name.
- **`app_name`** is the Xcode target's and the program's name: ASCII letters and digits, starting with a letter. Empty derives it from `display_name`, so "Sample Game" becomes `SampleGame`.
- **`identifier`** is the bundle identifier. Empty gives `com.example.APP_NAME`, a placeholder you change when you sign.
- **`program`** is the Ruby program the app runs, relative to `game_path`. Empty starts your game as any app does. Name one of yours to start it another way.
- **`icon`** is a folder, a glob such as `icons/icon-*.png`, or a PNG, relative to the repository's root. The workflow takes the 1024 by 1024 PNG, from which Xcode makes every other size. Without one the app gets a plain generated icon, and the run warns you.
- **`orientations`** reads like `iphone: portrait landscape; ipad: all`, which is the default. The words are `portrait`, `upside-down`, `landscape-left`, `landscape-right`, `landscape` (both), and `all`. A list without `iphone:` or `ipad:` sets both.
- **`audio_category`** is the audio session's category, which replaces what `t.audio.mixwithsystem` chooses: `ambient`, `solo-ambient`, `playback`, or `default`. It's empty by default, which leaves [sound and the silent switch](phone-behavior.md#sound-and-the-silent-switch) to your game.
- **`hide_status_bar`** is false by default, so the status bar [follows the game's window](phone-behavior.md#the-screen), as in LÖVE. When true, the app also asks iOS to hide it, though on an iPad a game whose window is not fullscreen still shows it.
- **`kit_questions`** names a text file of playtest questions. A line such as `Does the paddle follow your finger? | y/n` becomes a numbered question with blanks for an answer and a note. The types are `y/n`, `yes/no`, `yes/no + text`, `rating` (1 to 5), `choice: a/b/c`, and `text`. The kit carries the questions as `APP_NAME-results.txt`, with the game's and Lota's commits already filled in. Empty uses a short generic questionnaire.
- **`artifact_name`** names the kit's artifact, `ios-kit` by default. Give each call its own name if one workflow calls the kit twice.
- **`project_run`** checks the kit an earlier run built instead of building a new one.

These inputs change only CI's Simulator runs, and never the app:

- **`smoke_env`** passes `NAME=VALUE` pairs, separated by spaces, to the game in each normal launch. Give your game a setting that makes it play itself and quit, and pass it here, so CI sees more than a title screen.
- **`smoke_expect`** is a Ruby regular expression the game's output must match.
- **`smoke_seconds`** is how long a normal launch may run, 40 by default.
- **`touch_env`** adds pairs to `smoke_env` for the launch the touch test taps, such as one that keeps the game running longer.
- **`extra_launches`** adds portrait launches, separated by `;`, each with pairs of its own, such as a replay of a saved game.
