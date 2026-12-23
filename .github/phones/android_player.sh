#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Runs Lota's app for Android (rake android:player) on the emulator adb is
# connected to, for .github/workflows/phones.yml, with test/games/phone
# zipped as a .lota in the Download folder, which Android's media store
# gives by a content:// URI with no file name in it, as a file manager and
# a download do. Android must offer the app for it, and then three times,
# each into a folder of its own under OUT:
#
# 1. Opened by itself, the app shows the no-game screen, and a .lota opened
#    while it shows, which reaches it as a dropped file, plays.
# 2. A .lota opened while the app isn't running plays.
# 3. A .lota opened after the game of the last run quit plays too.
#
#   android_player.sh APK LOTA OUT
set -euo pipefail
apk=$1
game=$2
out=$3
identifier=org.setdef.lota
activity=$identifier/org.setdef.fledge.host.PlayerActivity
file="/storage/emulated/0/Download/Sample Game.lota"
mkdir -p "$out"

adb install -r "$apk"
adb push "$game" "$file"
adb shell "content call --uri content://media --method scan_file --arg '$file'" > /dev/null
id=$(adb shell "content query --uri content://media/external/file --projection _id:_display_name" |
  sed -n 's/.*_id=\([0-9]*\), _display_name=Sample Game\.lota.*/\1/p' | head -1)
[ -n "$id" ] || { echo "::error::the media store does not list $file"; exit 1; }
uri=content://media/external/file/$id

status=0
type=application/octet-stream
adb shell cmd package query-activities --brief -a android.intent.action.VIEW -d "$uri" -t "$type" |
  tee "$out/offered.txt"
grep -q "$identifier/" "$out/offered.txt" || { echo "::error::Android does not offer the app for a .lota"; status=1; }

# Clears the device's log, then copies it into $1/logcat.txt as it grows.
record() {
  mkdir -p "$1"
  log=$1/logcat.txt
  adb logcat -c
  adb logcat -v threadtime > "$log" &
  recorder=$!
}

stop_recording() {
  kill "$recorder" 2> /dev/null || true
  wait "$recorder" 2> /dev/null || true
}

# Waits up to $2 seconds for the launch's log to hold $1.
wait_for() {
  for _ in $(seq 1 "$2"); do
    if grep -q -- "$1" "$log"; then return 0; fi
    sleep 1
  done
  return 1
}

open_game() {
  adb shell am start -W -a android.intent.action.VIEW -d "$uri" -t "$type" -p "$identifier" \
    --grant-read-uri-permission
}

# What a crash of the app, and no other's, leaves in the log: Ruby's [BUG]
# report, or the system's line for a signal that ended the process.
crash="\[BUG\]\|Fatal signal.*($identifier)"

# Fails, naming $1, unless the game played to its end from the copy of the
# file, and the log holds each pattern after.
expect_play() {
  local name=$1
  shift
  wait_for "$identifier.host: .* exited with status" 180 || echo "::warning::Ruby did not exit within 180 s"
  stop_recording
  for pattern in "phone check: saved true" "phone check: quits after" \
    "$identifier.host: .* exited with status 0" "$@"; do
    if ! grep -q -- "$pattern" "$log"; then
      echo "::error::$name: the log has no line matching $pattern"
      status=1
    fi
  done
  if grep -- "$crash" "$log"; then
    echo "::error::$name: the app crashed"
    status=1
  fi
}

record "$out/no-game"
adb shell am start -W -n "$activity"
wait_for "$identifier *: .*lota" 120 || echo "::warning::the app printed nothing within 120 s"
sleep 10
adb exec-out screencap -p > "$out/no-game/shown.png"
if grep -- "$crash\|$identifier.host: .* exited" "$log"; then
  echo "::error::no-game: the app did not stay on the no-game screen"
  status=1
fi
open_game
# The no-game screen starts a dropped game by restarting with its path, so
# the game finds Lota.restart set, as in LÖVE, and doesn't restart again.
expect_play dropped "phone check: loaded on Android"

record "$out/cold"
adb shell am force-stop "$identifier"
open_game
expect_play cold "phone check: restarted in its process: true"

record "$out/again"
sleep 3
open_game
expect_play again "phone check: restarted in its process: true"

grep -h "phone check:\|$identifier" "$out"/*/logcat.txt | head -200 || true
exit $status
