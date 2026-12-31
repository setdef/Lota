#!/bin/bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Makes apps of games in test/games with the fuser, as a CI job of a game's
# developer does, and checks each as its player gets it
# (doc/contributors/ci.md, "Fuse"). Run from the checkout's root:
#
#   bash .github/fuser_apps.sh FUSER PLATFORM WORK GAME...
#
# FUSER is the folder that the fuser's archive was unpacked into, PLATFORM
# the platform of Lota's gem, and WORK a folder for all that this writes. The
# apps are in WORK/made/GAME, each as an archive and an installer.
#
# The fuser runs with the system's own PATH and variables alone, and
# MSYS2_PATH where it is set, as on the computer of a person with no Ruby. It
# makes test/games/fuser, a game with no Gemfile, while every request to the
# network fails, since nothing listens where https_proxy points. Asked for a
# game with gems then, it must say that it couldn't reach a server, and write
# nothing.
#
# Each app comes out of its archive into a folder with a space in its name.
# Its notices are checked, its seal on macOS, and that it has the system's
# installer. It must pass its own --lota-check, and then run with no Ruby on
# its PATH, as .github/fuse_check.rb says. test/games/fuse_sandbox runs in the
# macOS App Sandbox instead (.github/sandbox_run.sh).
#
# SOUND names the backend that OpenAL Soft must open a device with. Without
# it, the sound goes to its null backend. MESA names a folder of OpenGL DLLs,
# which go beside the program of test/games/fuse, for a Windows with no GPU.
set -euo pipefail

fuser_folder=$1
platform=$2
work=$3
shift 3
# Fledge names an app's folder NAME-PLATFORM, with Linux's platform without
# -gnu.
suffix=${platform%-gnu}
mkdir -p "$work/games" "$work/made" "$work/empty"
work=$(cd "$work" && pwd)

windows=
case "$platform" in
  *-mingw-ucrt)
    windows=true
    system=$(cygpath -u "$SYSTEMROOT")
    tar=$system/System32/tar.exe
    # Windows' programs read a path of its own form.
    native() { cygpath -m "$1"; }
    installer=-setup.exe
    ;;
  *-darwin) native() { echo "$1"; }; installer=.dmg ;;
  *) native() { echo "$1"; }; installer=.deb ;;
esac

# The folder that Fledge wrote, or that its archive has, in the folder $1.
root_in() { ls -d "$1"/*-"$suffix"; }

# The program of the app whose folder is $1.
program_of() {
  local name
  name=$(basename "$1")
  name=${name%-"$suffix"}
  case "$platform" in
    *-darwin) echo "$1/$name.app/Contents/MacOS/$name" ;;
    *-mingw-ucrt) echo "$1/$name.exe" ;;
    *) echo "$1/$name" ;;
  esac
}

# Runs a command, after its variables, with the PATH $1 and the system's own
# variables, from the root folder.
apart() {
  local path=$1
  shift
  if [ -n "$windows" ]; then
    (cd / && exec env -i SystemRoot="$SYSTEMROOT" SystemDrive="$SYSTEMDRIVE" windir="$SYSTEMROOT" PATH="$system/System32:$system" \
      USERPROFILE="$USERPROFILE" APPDATA="$APPDATA" LOCALAPPDATA="$LOCALAPPDATA" TEMP="$(native "$work")" TMP="$(native "$work")" "$@")
  else
    (cd / && exec env -i PATH="$path" HOME="$HOME" "$@")
  fi
}

# Runs the fuser's program with the variables before --build, and what is
# after it.
fuser() {
  local variables=()
  [ -z "${MSYS2_PATH:-}" ] || variables=(MSYS2_PATH="$MSYS2_PATH")
  while [ "$1" != --build ]; do
    variables+=("$1")
    shift
  done
  apart /usr/bin:/bin:/usr/sbin:/sbin ${variables[@]+"${variables[@]}"} "$fuser_program" "$@"
}

archive_game() {
  if [ -n "$windows" ]; then
    # test/games/fuse has links to LÖVE's files, which -L follows, as zip does.
    (cd "test/games/$1" && files=(*) && "$tar" -c -L --format zip -f "$(native "$work/games/$1.lota")" "${files[@]}")
  else
    (cd "test/games/$1" && zip -q -r -X "$work/games/$1.lota" .)
  fi
}

# Makes the app of the game $1.
make_app() {
  local variables=()
  [ "$1" != fuser ] || variables=(https_proxy=http://127.0.0.1:9)
  archive_game "$1"
  fuser ${variables[@]+"${variables[@]}"} --build "$(native "$work/games/$1.lota")" "$(native "$work/made/$1")"
}

# Unpacks the archive of the app of the game $1, and leaves its folder in
# root.
unpack_app() {
  local place="$work/run/$1/My Games"
  mkdir -p "$place"
  if [ -n "$windows" ]; then
    (cd "$place" && "$tar" -xf "$(native "$(ls "$work/made/$1"/*.zip)")")
  else
    tar -xzf "$(ls "$work/made/$1"/*.tar.gz)" -C "$place"
  fi
  root=$(root_in "$place")
}

# Runs the app of the game $1 whose program is $2.
run_app() {
  local status=0 out="$work/$1.out" err="$work/$1.err" variables=() backend=()
  if [ -n "${SOUND:-}" ]; then
    variables=(ALSOFT_LOGLEVEL=3)
    backend=("$err" "$SOUND")
  else
    variables=(ALSOFT_DRIVERS=null)
  fi
  [ -z "${DISPLAY:-}" ] || variables+=(DISPLAY="$DISPLAY")
  if [ "$1" = fuse ] && [ -n "${MESA:-}" ]; then
    # GALLIUM_DRIVER chooses llvmpipe, and LP_PERF turns off its linear
    # rasterizer, as windows.yml has its tests draw.
    cp "$MESA"/* "$(dirname "$2")"
    variables+=(GALLIUM_DRIVER=llvmpipe LP_PERF=no_rast_linear)
  fi
  apart "$work/empty" "${variables[@]}" "$2" > "$out" 2> "$err" || status=$?
  echo "exit status: $status"
  echo "--- stdout"
  cat "$out"
  echo "--- stderr"
  cat "$err"
  ruby .github/fuse_check.rb "$status" "$out" "$1" ${backend[@]+"${backend[@]}"}
}

check_app() {
  local game=$1 root program resources status=0
  make_app "$game"
  unpack_app "$game"
  [ -f "$(root_in "$work/made/$game")$installer" ] || { echo "the fuser wrote no $installer"; return 1; }
  program=$(program_of "$root")
  resources=$root
  if [[ $platform = *-darwin ]]; then
    resources=${program%/MacOS/*}/Resources
    codesign --verify --deep --strict --verbose=2 "${program%/Contents/*}"
  fi
  ruby .github/fuse_check.rb notices "$resources" "$platform"
  apart "$work/empty" "$program" --lota-check > "$work/$game.check" 2>&1 || status=$?
  cat "$work/$game.check"
  [ "$status" = 0 ]
  grep -F "The game's code loads, and so do the app's gems: " "$work/$game.check"
  if [ "$game" = fuse_sandbox ]; then
    bash .github/sandbox_run.sh "${program%/Contents/*}" "$work/sandbox"
  else
    run_app "$game" "$program"
  fi
}

fuser_program=$(program_of "$(root_in "$(cd "$fuser_folder" && pwd)")")
[[ $platform != *-darwin ]] || codesign --verify --deep --strict --verbose=2 "${fuser_program%/Contents/*}"

echo "=== fuse_gems, with no network"
archive_game fuse_gems
status=0
fuser https_proxy=http://127.0.0.1:9 --build "$(native "$work/games/fuse_gems.lota")" "$(native "$work/offline")" \
  > "$work/offline.out" 2>&1 || status=$?
cat "$work/offline.out"
[ "$status" = 1 ]
[ ! -e "$work/offline" ]
grep -F "Bundler couldn't reach a server" "$work/offline.out"

# Each game's checks run in a Bash of their own, since Bash ignores set -e in
# a command whose status is asked for.
failed=()
for game in "$@"; do
  echo "=== $game"
  set +e
  (set -e; check_app "$game")
  status=$?
  set -e
  [ "$status" = 0 ] || failed+=("$game")
done
if [ "${#failed[@]}" -gt 0 ]; then
  echo "::error::the apps of these games failed: ${failed[*]}"
  exit 1
fi
echo "✅ the fuser made an app of each game, and each app passed: $*"
