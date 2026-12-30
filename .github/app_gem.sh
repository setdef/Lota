#!/bin/bash
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# Installs the gem that developers install, Lota's app (tasks/lota_gem.rb),
# with the Ruby on PATH, into an empty gem folder, and does with it what a
# developer does: runs a game that opens a window, runs one with a Gemfile,
# installs its gems for Lota's Ruby, runs its tests and irb there, and fuses
# it. It needs no Ruby 4.1, and refuses one, which could hide that something
# ran on it. Fusing needs the network, and a window needs a display.
#
#   bash .github/app_gem.sh GEM [NAME=VALUE...]
#
# Each NAME=VALUE goes in the environment of the game with a window alone.
# MESA names a folder of OpenGL DLLs to put beside the app's programs, for a
# Windows with no GPU.
set -euo pipefail

gem_file=$1
shift
work=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/app-gem.XXXXXX")
case "$(uname -s)" in
  MINGW* | MSYS*)
    # What cmd.exe and Ruby run, as a developer's shell does, not the Ruby
    # script beside it. They read C:/ paths alone.
    bat=.bat
    work=$(cygpath -m "$work")
    gem_file=$(cygpath -m "$gem_file")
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
lota_exec="$work/gems/bin/lota-exec$bat"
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

# A game with a Gemfile, which asks for Lota, for a gem on RubyGems.org, and
# for one of its own, with a test.
game="$work/game"
mkdir -p "$game/gems/sample_dice/lib"
echo 'Gem::Specification.new("sample_dice", "0.1.0") { |gem| gem.summary = "Dice"; gem.authors = ["Lota"]; gem.files = ["lib/sample_dice.rb"] }' \
  > "$game/gems/sample_dice/sample_dice.gemspec"
echo 'SAMPLE_DICE = 6' > "$game/gems/sample_dice/lib/sample_dice.rb"
cat > "$game/Gemfile" <<'RUBY'
source "https://rubygems.org"
gem "lota"
gem "rainbow"
gem "sample_dice", path: "gems/sample_dice"
gem "minitest", group: :test
RUBY
echo 'def Lota.conf(t) = (t.modules.window = false)' > "$game/conf.rb"
cat > "$game/main.rb" <<'RUBY'
require "rainbow"
require "sample_dice"
def Lota.load(_arguments)
  puts "ruby #{RUBY_VERSION}, dice #{SAMPLE_DICE}, #{Gem.loaded_specs.fetch('rainbow').full_name}, lota #{Lota::VERSION}"
  Lota::Event.quit(3)
end
RUBY
cat > "$game/dice_test.rb" <<'RUBY'
require "minitest/autorun"
require "lota"
class DiceTest < Minitest::Test
  def test_the_ruby = assert_equal("4.1.0", RUBY_VERSION)
end
RUBY
cd "$game"
expect 0 "Bundle complete" bundler install
expect 1 "run lota-exec bundle install" "$lota" .
expect 0 "Bundle complete" "$lota_exec" bundle install
expect 3 "ruby 4.1.0, dice 6, rainbow-" "$lota" .
expect 3 "ruby 4.1.0, dice 6, rainbow-" bundler exec lota .
expect 0 "1 runs, 1 assertions, 0 failures" "$lota_exec" bundle exec ruby dice_test.rb
expect 0 "irb " "$lota_exec" irb --version

# The app of a game holds Lota once, and one Ruby.
expect 0 "Built the app" "$lota" fuse . --out "$work/fused"
found=$(find "$work/fused" -path "$work/fused/fuse-*" -prune -o -type d -path '*/gems/*/gems/lota-[0-9]*' -prune -print)
[ "$(echo "$found" | wc -l)" -eq 1 ] || fail "the app holds other than one gem of Lota's: $found"
[ -f "$found/notices.json" ] || fail "the app's Lota isn't the library"
[ ! -e "$found/libexec" ] || fail "the app holds Lota's whole app, with a second Ruby"

rm -rf "$work"
echo "✅ $(basename "$gem_file") installs with Ruby $(ruby -e 'print RUBY_VERSION') and runs games on Lota's Ruby"
