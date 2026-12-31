<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Files and Folders

What Lota reads and writes: a game's folder, a `.lota`, the files that the fuser makes, and the folders where a game saves and Lota keeps things.

## A game's folder

| File | What it's for |
| --- | --- |
| `main.rb` | The game. Lota runs it after it opens the window. |
| `conf.rb` | Settings, in `Lota.conf`. Lota runs it before anything else of the game's. You can leave it out. |
| `Gemfile`, `Gemfile.lock` | The gems that the game uses, if it uses any. |
| Everything else | Yours. `require` and `Lota::Filesystem` both find files from the game's folder. |

`Lota::Settings`, in the reference, lists every setting.

## What a `.lota` can hold

A `.lota` is a game's folder as a zip file, with `main.rb` at its top. Lota and the fuser refuse one with an entry that wouldn't unpack to the same file on every system, and name the entry:

- a path that leaves the folder, such as `../main.rb`;
- two names that differ only by case, such as `Ship.png` and `ship.png`;
- a name with `< > : " | ? * \` or a control character in it, or one that ends in a dot or a space;
- a name that Windows keeps for a device, such as `CON` or `aux.txt`;
- a name that isn't UTF-8;
- native code: a `.so`, `.bundle`, `.dll`, or `.dylib`;
- a symbolic link.

On Windows, Lota also refuses an entry whose unpacked path would be longer than 259 characters, unless long paths are turned on.

To the game, `Lota::Filesystem.source` is the `.lota`. The game's Ruby runs from [an unpacked copy](#where-lota-keeps-things), so `require`, `__dir__`, and `File` work as they do in a folder.

## What the fuser writes

For a game that's called Sample Game, the fuser writes these, beside the `.lota` or in the folder that you name:

| System | The installer | The archive |
| --- | --- | --- |
| macOS | `Sample Game-arm64-darwin.dmg`, from which a player drags the app to Applications | `Sample Game-arm64-darwin.tar.gz` |
| Windows | `Sample Game-x64-mingw-ucrt-setup.exe`, which installs the game for the person who runs it, without an administrator, and adds it to the Start menu and to Windows' list of installed apps | `Sample Game-x64-mingw-ucrt.zip` |
| Linux | `Sample Game-x86_64-linux.deb`, which adds the game to the desktop's menu | `Sample Game-x86_64-linux.tar.gz` |

On ARM64, the names have `aarch64-mingw-ucrt` on Windows and `aarch64-linux` on Linux. Beside each file is its SHA-256, in a file whose name ends in `.sha256`. The folder that the archive was packed from is there too.

The app's name is `t.window.title`, or else `t.title`, or else the name of the `.lota`.

## Which systems an app runs on

| System | Needs |
| --- | --- |
| macOS | macOS 26 or newer, on Apple silicon |
| Windows | Windows 11, on x64 or ARM64, whichever the app was made on |
| Linux on x86_64 | glibc 2.35 or newer, as in Ubuntu 22.04 and Debian 12, and a desktop with X11 or Wayland and OpenGL |
| Linux on ARM64 | glibc 2.39 or newer, as in Ubuntu 24.04 and Debian 13, and the same kind of desktop |

A gem with compiled code can need a newer Linux than these.

## Icons

`--icon icons/icon` names a set of files in your game by their path, without what comes after `icon`. The fuser takes the files for the system that it runs on, and stops when that system's are missing:

| System | Files |
| --- | --- |
| macOS | `icons/icon.icns` |
| Windows | `icons/icon.ico`, with the sizes from 16 to 256 pixels |
| Linux | `icons/icon-16.png`, `-32`, `-64`, `-128`, `-256`, and `-512`: at least one of them |

This is the icon that a system shows for the app. The icon of the game's window is `t.window.icon`.

## Where a game saves

`Lota::Filesystem` writes to one folder, the game's save folder, which `Lota::Filesystem.save_directory` returns. Its name is `t.identity`, or else the name of the game's folder or `.lota`.

| System | An app | A game that `lota` or Lota's app runs |
| --- | --- | --- |
| macOS | `~/Library/Application Support/IDENTITY` | `~/Library/Application Support/Lota/IDENTITY` |
| Windows | `%APPDATA%\IDENTITY` | `%APPDATA%\Lota\IDENTITY` |
| Linux | `~/.local/share/IDENTITY` | `~/.local/share/lota/IDENTITY` |

On Linux, `XDG_DATA_HOME` takes the place of `~/.local/share` where it's set. A Mac app in the App Sandbox saves in its container, under `~/Library/Containers`.

## Where Lota keeps things

Lota unpacks each `.lota` that it plays into a folder of its own, and plays it from there the next time. You can delete these folders whenever you like. Lota makes them again.

| System | Folder |
| --- | --- |
| macOS | `~/Library/Caches/Lota/games` |
| Windows | `%LOCALAPPDATA%\Lota\Cache\games` |
| Linux | `~/.cache/lota/games`, or `lota/games` in `XDG_CACHE_HOME` |

The fuser keeps nothing on your computer but the apps that it makes.

## What is in an app

An app is a folder. On macOS it's `Sample Game.app`, with these in `Contents/Resources`:

| Path | What it is |
| --- | --- |
| `app/game/IDENTITY` | Your game, as plain files |
| `app/NOTICES.txt` | The licenses and notices of Lota and the libraries that it uses |
| `notices/NOTICES.txt` | The licenses and notices of Ruby and what comes with it |

The rest is Ruby, its standard library, Lota, and your game's gems.
