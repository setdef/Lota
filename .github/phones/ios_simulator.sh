#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Runs test/games/phone's Simulator build in a new Simulator of each
# device type named, for .github/workflows/phones.yml, each into a folder
# of its own under OUT with the app's log and screenshots. The host sends
# the game's output to the unified log under the app's identifier
# (ext/lota/phone/host/ios/Host/main.m), and simctl passes the game
# PHONE_CHECK_SECONDS as SIMCTL_CHILD_PHONE_CHECK_SECONDS. The game must
# say that its first run's restart ran it again in the same process, that
# it drew, that graphics from another thread raised ThreadError, that
# it decoded the AIFF and M4A sounds phones.yml gives it, which only Core
# Audio decodes, at their own 48000 Hz (LÖVE's other decoders refuse them,
# and ModPlug, which can take any file, gives Decoder.h:64's 44100 Hz),
# and that it quits. Lota must say that the game quit with status 0, and
# the game must then start again, as a LÖVE game that quits does on iOS.
#
# The audio session, the status bar, and the controllers are read from
# outside the app, by app_probe.m, which the check builds and loads into it.
# The game must have as many joysticks as iOS has controllers, so none for
# the accelerometer, as LÖVE has none. The status bar must show while the
# game's window is not fullscreen, and go once the game asks for fullscreen.
# The app, as built, has no category, so
# LÖVE's boot gives it playback, mixing with other apps, until the game asks
# not to mix, and again when it starts again. A copy of the app whose
# Info.plist has ambient must have ambient at each start instead, and
# playback only once the game asks.
#
#   ios_simulator.sh APP IDENTIFIER OUT DEVICE_TYPE...
set -euo pipefail
app=$1
identifier=$2
out=$3
shift 3
# shellcheck disable=SC2016 # Ruby, not the shell, reads the program.
runtime=$(xcrun simctl list runtimes -j | /usr/bin/ruby -rjson -e '
  print JSON.parse($stdin.read)["runtimes"].select { |r| r["platform"] == "iOS" && r["isAvailable"] }
    .max_by { |r| Gem::Version.new(r["version"]) }.fetch("identifier")')
echo "runtime $runtime"
status=0
mkdir -p "$out"
probe=$(cd "$out" && pwd)/app_probe.dylib
xcrun -sdk iphonesimulator clang -dynamiclib -fobjc-arc -fmodules -arch "$(uname -m)" -mios-simulator-version-min=16.0 \
  -o "$probe" "$(dirname "$0")/app_probe.m"
# The app whose developer chose a category, as one edits a host's Info.plist.
ambient=$(mktemp -d "${TMPDIR:-/tmp}/ambient.XXXXXX")/$(basename "$app")
cp -R "$app" "$ambient"
plutil -replace LotaAudioSessionCategory -string ambient "$ambient/Info.plist"

# Runs the app at $1 in the Simulator $udid, keeps its log and screenshot
# in $2, and checks that its audio session began by going through $3, its
# categories in order, each followed by a semicolon. A later run of the game
# may have gone further by the time the app ends.
run() {
  local app=$1 dir=$2 expected=$3 since pattern heard
  mkdir -p "$dir"
  xcrun simctl install "$udid" "$app"
  since=$(date "+%Y-%m-%d %H:%M:%S")
  SIMCTL_CHILD_PHONE_CHECK_SECONDS=12 SIMCTL_CHILD_DYLD_INSERT_LIBRARIES=$probe \
    xcrun simctl launch "$udid" "$identifier"
  sleep 6
  xcrun simctl io "$udid" screenshot "$dir/drawn.png" > /dev/null 2>&1 || true
  for _ in $(seq 1 120); do
    read_log "$since" "$dir"
    # The run after the quit restarts too, as the first did. The host's
    # line means that the Ruby program ended, so nothing more will come.
    if [ "$(grep -c "phone check: restarts in process" "$dir/app.log")" -ge 2 ] ||
      grep -q "exited with status" "$dir/app.log"; then break; fi
    sleep 2
  done
  sleep 1
  read_log "$since" "$dir"
  xcrun simctl terminate "$udid" "$identifier" > /dev/null 2>&1 || true
  for pattern in "phone check: restarted in its process: true" \
    "phone check: loaded on iOS" "phone check: drew frame 1" "phone check: another thread: ThreadError" \
    "phone check: audio playing true" "phone check: decoded ping.aiff at 48000 Hz, 2 channels" \
    "phone check: decoded ping.m4a at 48000 Hz, 2 channels" "phone check: set_mix_with_system(false) true" \
    "phone check: set_fullscreen(true) true" \
    "phone check: quits after" "Lota: the game quit with status 0,"; do
    if ! grep -q -- "$pattern" "$dir/app.log"; then
      echo "::error::$dir: the log has no line matching $pattern"
      status=1
    fi
  done
  if [ "$(grep -c "phone check: restarts in process" "$dir/app.log")" -lt 2 ]; then
    echo "::error::$dir: the game did not start again after it quit"
    status=1
  fi
  # iOS's default, before the game boots, is not the game's.
  heard=$(sed -n 's/.*audio session: AVAudioSessionCategory//p' "$dir/app.log" |
    grep -v "^SoloAmbient," | tr '\n' ';')
  if [[ $heard != "$expected"* ]]; then
    echo "::error::$dir: the audio session went through $heard, not $expected"
    status=1
  fi
  # The last count before the game gave its own.
  if ! awk '/ controllers: / { seen = $NF } /phone check: joysticks / { exit $NF != seen + 0 }' "$dir/app.log"; then
    echo "::error::$dir: the game's joysticks are not iOS's controllers"
    status=1
  fi
  # The first time only: after a restart, SDL has set the bar itself.
  if ! awk '
    / status bar: / { bar = $NF; if (shown && bar == "hidden") went = 1 }
    /phone check: joysticks / && !asked { asked = 1; shown = bar == "shown" }
    END { exit !went }' "$dir/app.log"; then
    echo "::error::$dir: the status bar did not show and then go when the game went fullscreen"
    status=1
  fi
  grep -h "phone check:\|Lota: \|exited with status\|audio session: \|status bar: \|controllers: " "$dir/app.log" || true
  find ~/Library/Logs/DiagnosticReports -name "*.ips" -newer "$dir/drawn.png" -exec cp {} "$dir/" \; 2> /dev/null || true
}

# The app's lines since $1, into $2/app.log.
read_log() {
  xcrun simctl spawn "$udid" log show --start "$1" --style compact --info --debug \
    --predicate "subsystem == \"$identifier\"" > "$2/app.log" 2> /dev/null || true
}

for device in "$@"; do
  dir=$out/${device// /-}
  # shellcheck disable=SC2016
  type=$(xcrun simctl list devicetypes -j | /usr/bin/ruby -rjson -e '
    print JSON.parse($stdin.read)["devicetypes"].find { |t| t["name"] == ARGV[0] }&.fetch("identifier").to_s' "$device")
  if [ -z "$type" ]; then
    echo "::warning::this Xcode has no $device; skipped"
    continue
  fi
  udid=$(xcrun simctl create "phone-check" "$type" "$runtime")
  xcrun simctl bootstatus "$udid" -b > /dev/null
  run "$app" "$dir" "Playback, mixWithOthers on;Playback, mixWithOthers off;Playback, mixWithOthers on;"
  run "$ambient" "$dir-ambient" "Ambient, mixWithOthers off;Playback, mixWithOthers off;Ambient, mixWithOthers off;"
  xcrun simctl shutdown "$udid" || true
  xcrun simctl delete "$udid" || true
done
exit $status
