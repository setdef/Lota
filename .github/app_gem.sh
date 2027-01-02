#!/bin/bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Installs the gem that developers install, Lota's app
# (tasks/lota_gem.rb), with the Ruby on PATH, into an empty gem folder,
# and does with it what a developer does: runs a game that opens a
# window, installs the gems of one with a Gemfile with the ruby in the
# folder RUBY, runs it, runs its test there, and makes an app of it with
# the fuser. The Ruby on PATH can't be a 4.1, which could hide that
# something ran on it. It takes the network, and a window needs a
# display.
#
#   bash .github/app_gem.sh GEM RUBY FUSER [NAME=VALUE...]
#
# RUBY is a ruby of outfit-rb/builds, of the release that mise.toml pins. The
# script works on a copy of it, and installs nothing in it. FUSER is the
# folder that has the fuser's archive.
#
# Each NAME=VALUE goes in the environment of the game with a window alone.
# One gem of the game's compiles, unless NO_COMPILER is set.
# MESA names a folder of OpenGL DLLs to put beside the app's programs, for a
# Windows with no GPU.
set -euo pipefail

gem_file=$1
ruby_folder=$2
fuser_folder=$3
root=$PWD
shift 3
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/app-gem.XXXXXX")
case "$(uname -s)" in
  MINGW* | MSYS*)
    # What cmd.exe and Ruby run, as a developer's shell does, not the Ruby
    # script beside it. They read C:/ paths alone.
    bat=.bat
    work=$(cygpath -m "$work")
    gem_file=$(cygpath -m "$gem_file")
    ruby_folder=$(cygpath -m "$ruby_folder")
    fuser_folder=$(cygpath -m "$fuser_folder")
    root=$(cygpath -m "$root")
    ;;
  *) bat= ;;
esac
rubygems() { ruby -e 'require "rubygems/gem_runner"; Gem::GemRunner.new.run(ARGV)' -- "$@"; }
bundler() { ruby -e 'load Gem.bin_path("bundler", "bundle")' -- "$@"; }
fail() {
  echo "::error::$1"
  exit 1
}
# Runs the command after the status and the text that are expected of it.
expect() {
  local status=0 wanted=$1 text=$2 output
  shift 2
  echo "\$ $*"
  output=$("$@" 2>&1) || status=$?
  echo "$output"
  [ "$status" = "$wanted" ] || fail "exited with $status, not $wanted"
  [[ $output == *"$text"* ]] || fail "printed no \"$text\""
}

ruby -v
[[ $(ruby -e 'print RUBY_VERSION') != 4.1.* ]] || fail "this Ruby is a 4.1; check the gem with another"
version=$(ruby -r ./lib/lota/version -e 'print Lota::VERSION')

# Another Ruby's variables, and a gem of another version of Lota's, none of
# which may reach a game.
export GEM_HOME="$work/gems" GEM_PATH="$work/gems" RUBYOPT=-W1 XDG_CACHE_HOME="$work/cache" BUNDLE_USER_HOME="$work/bundler"
export ALSOFT_DRIVERS="${ALSOFT_DRIVERS:-null}"
rubygems install --local --no-document "$gem_file"
app=$(ls -d "$work"/gems/gems/lota-*/libexec)
[ -z "${MESA:-}" ] || cp "$MESA"/*.dll "$app"
lota="$work/gems/bin/lota$bat"
for notices in "$app/app/NOTICES.txt" "$app/notices/NOTICES.txt"; do
  [ -f "$notices" ] || fail "the gem has no $notices"
done
expect 0 "Lota $version" "$lota" --version

# A game with a window, given arguments, started from another folder.
mkdir -p "$work/window" "$work/else where"
cat > "$work/window/main.rb" <<'RUBY'
def Lota.load(arguments)
  puts "ruby #{RUBY_VERSION}, #{Lota::Graphics.dimensions.join('x')}, #{arguments.inspect}, in #{File.basename(Dir.pwd)}, RUBYOPT #{ENV['RUBYOPT'].to_s.include?('-W1')}"
end

def Lota.draw
  Lota::Graphics.clear(1, 1, 0, 1)
  Lota::Event.quit(3)
end
RUBY
(cd "$work/else where" && expect 3 'ruby 4.1.0, 800x600, ["--level", "2 x"], in else where, RUBYOPT false' \
  env "$@" "$lota" "$work/window" --level "2 x")

# A game with a Gemfile, which asks for gems on RubyGems.org, and for one of
# its own, with a test.
game="$work/game"
mkdir -p "$game/gems/sample_dice/lib"
echo 'Gem::Specification.new("sample_dice", "0.1.0") { |gem| gem.summary = "Dice"; gem.authors = ["Lota"]; gem.files = ["lib/sample_dice.rb"] }' \
  > "$game/gems/sample_dice/sample_dice.gemspec"
echo 'SAMPLE_DICE = 6' > "$game/gems/sample_dice/lib/sample_dice.rb"
cat > "$game/Gemfile" <<'RUBY'
source "https://rubygems.org"
gem "rainbow"
gem "sample_dice", path: "gems/sample_dice"
gem "minitest", group: :test
RUBY
echo 'def Lota.conf(t) = (t.modules.window = false)' > "$game/conf.rb"
cat > "$game/main.rb" <<'RUBY'
require "rainbow"
require "sample_dice"
require "bcrypt" if Gem.loaded_specs.key?("bcrypt")
def Lota.load(_arguments)
  compiled = defined?(BCrypt) ? BCrypt::Password.create("a", cost: 4) == "a" : "none"
  lota = Gem.loaded_specs["lota"]
  kind = lota && (File.file?(File.join(lota.full_gem_path, "notices.json")) ? "the library" : "the app")
  puts "ruby #{RUBY_VERSION}, dice #{SAMPLE_DICE}, #{Gem.loaded_specs.fetch('rainbow').name}, compiled #{compiled}, lota #{kind}"
  Lota::Event.quit(3)
end
RUBY
cat > "$game/dice_test.rb" <<'RUBY'
require "minitest/autorun"
class DiceTest < Minitest::Test
  def test_the_ruby = assert_equal("4.1.0", RUBY_VERSION)
end
RUBY
cd "$game"
expect 0 "Bundle complete" bundler install
expect 1 "the command ruby runs ruby $(ruby -e 'print RUBY_VERSION') " "$lota" .

# With RUBY first on the PATH, in a developer's shell with none of the
# variables above, whose gems go in the folder of RUBY.
theirs="$work/their-ruby"
cp -R "$ruby_folder" "$theirs"
with_ruby() {
  local path=$theirs/bin
  [ -z "$bat" ] || path=$(cygpath -u "$path")
  env -u GEM_HOME -u GEM_PATH -u RUBYOPT PATH="$path:$PATH" "$@"
}
compiled=none
if [ -z "${NO_COMPILER:-}" ]; then
  echo 'gem "bcrypt"' >> Gemfile
  compiled=true
fi
# Ruby 3.4's Bundler, which the lockfile lists, fails on Ruby 4.1.
expect 0 "Bundle updated" with_ruby ruby -S bundle _4.1.4_ update --bundler
expect 0 "Bundle complete" with_ruby ruby -S bundle install
expect 3 "ruby 4.1.0, dice 6, rainbow, compiled $compiled" with_ruby env GEM_HOME="$work/gems" "$lota" .
expect 0 "1 runs, 1 assertions, 0 failures" with_ruby ruby -S bundle exec ruby dice_test.rb

# The same with Lota in the Gemfile, and installed on RUBY. The lockfile is
# written again, at the version this run built, since RubyGems.org may have
# a newer one.
echo "gem \"lota\", \"$version\"" >> Gemfile
rm Gemfile.lock
expect 0 "1 gem installed" with_ruby ruby "$root/tasks/gem_command.rb" install --local --no-document "$gem_file"
expect 0 "Bundle complete" with_ruby ruby -S bundle install
grep -F "lota ($version" Gemfile.lock || fail "the lockfile has no Lota"
expect 3 "ruby 4.1.0, dice 6, rainbow, compiled $compiled, lota the library" with_ruby "$theirs/bin/lota$bat" .
expect 3 "ruby 4.1.0, dice 6, rainbow, compiled $compiled, lota the library" with_ruby ruby -S bundle exec lota .

# The app that the fuser makes of that game, whose lockfile has the gem of
# Lota's app, holds Lota once, and one Ruby.
mkdir -p "$work/fuser"
if [ -n "$bat" ]; then
  tar="$(cygpath -u "$SYSTEMROOT")/System32/tar.exe"
  (cd "$work/fuser" && "$tar" -xf "$(ls "$fuser_folder"/*.zip)")
  "$tar" -c --format zip -f "$work/game.lota" Gemfile Gemfile.lock conf.rb main.rb gems
else
  tar -xzf "$(ls "$fuser_folder"/*.tar.gz)" -C "$work/fuser"
  zip -q -r -X "$work/game.lota" Gemfile Gemfile.lock conf.rb main.rb gems
fi
case "$(uname -s)" in
  Darwin) fuser=$(ls "$work"/fuser/*/*.app/Contents/MacOS/"Lota Fuser") ;;
  Linux) fuser="$(ls -d "$work"/fuser/*)/Lota Fuser" ;;
  *) fuser="$(ls -d "$work"/fuser/*)/Lota Fuser.exe" ;;
esac
expect 0 "$work/fused/" "$fuser" --build "$work/game.lota" "$work/fused"
found=$(find "$work/fused" -type d -path '*/gems/*/gems/lota-[0-9]*' -prune -print)
[ "$(echo "$found" | wc -l)" -eq 1 ] || fail "the app holds other than one gem of Lota's: $found"
[ -f "$found/notices.json" ] || fail "the app's Lota isn't the library"
[ ! -e "$found/libexec" ] || fail "the app holds Lota's whole app, with a second Ruby"

rm -rf "$work"
echo "✅ $(basename "$gem_file") installs with Ruby $(ruby -e 'print RUBY_VERSION') and runs games on Lota's Ruby"
