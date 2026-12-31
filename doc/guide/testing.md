<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: CC-BY-SA-4.0
-->

# Testing a Game

Lota's modules exist only in a game that `lota` runs, and `require "lota"` fails anywhere else. So a game has three kinds of test. Put as much of your game as you can within reach of the first kind, which starts neither Lota nor a window.

The examples test a game with a ship that moves and shoots, with [Minitest](https://minite.st). They take these gems in the game's `Gemfile`, [installed as any gem of a game is](../../README.md#gems-tests-and-irb):

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# Gemfile
source "https://rubygems.org"

group :test do
  gem "minitest"
  gem "minitest-mock"
end
```
<!-- SPDX-SnippetEnd -->

## The game's rules, in plain Ruby

Keep scoring, movement, and collisions in classes that never call Lota. Any test library can test those, on any Ruby:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# score.rb
class Score
  attr_reader :points

  def initialize = @points = 0
  def hit(speed) = @points += (speed > 100 ? 20 : 10)
end
```
<!-- SPDX-SnippetEnd -->

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# test/score_test.rb
require "minitest/autorun"
require_relative "../score"

class ScoreTest < Minitest::Test
  def test_a_fast_hit_counts_twice
    score = Score.new
    score.hit(150)

    assert_equal 20, score.points
  end
end
```
<!-- SPDX-SnippetEnd -->

```sh
bundle exec ruby test/score_test.rb
```

## The classes that call Lota, inside Lota

A few classes have to call Lota. Here is one:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# ship.rb
class Ship
  attr_reader :x, :shots

  def initialize = (@x, @shots = 400, 0)

  def update(dt)
    @x -= 200 * dt if Lota::Keyboard.down?(:left)
    @x += 200 * dt if Lota::Keyboard.down?(:right)
  end

  def keypressed(key) = (@shots += 1 if key == :space)
  def draw = Lota::Graphics.circle(:fill, @x, 300, 8)
end
```
<!-- SPDX-SnippetEnd -->

Its tests are a second game, in a folder such as `test/engine`, that runs them in `Lota.load` and quits with their status, as LÖVE's own tests are a game that LÖVE runs. With the window and graphics off, it doesn't open a window or need a display, so it runs on a CI service too:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# test/engine/Gemfile
eval_gemfile "../../Gemfile"   # your game's gems, with "minitest" and "minitest-mock"
```
<!-- SPDX-SnippetEnd -->

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# test/engine/conf.rb
def Lota.conf(t)
  t.modules.window = false     # leave both on for tests that draw
  t.modules.graphics = false
end
```
<!-- SPDX-SnippetEnd -->

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# test/engine/main.rb
require "minitest"             # "minitest/autorun" would run the tests after the game has ended
require "minitest/mock"

GAME = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(GAME)                     # require "ship" finds your game's ship.rb
Lota::Filesystem.mount_full_path(GAME, "")   # and Lota finds your game's images and sounds
Dir[File.join(__dir__, "*_test.rb")].each { |file| require file }

def Lota.load(arguments)
  Lota::Event.quit(Minitest.run(arguments.dup) ? 0 : 1)
end
```
<!-- SPDX-SnippetEnd -->

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# test/engine/ship_test.rb
require "ship"

class ShipTest < Minitest::Test
  def test_a_ship_moves_right_while_the_key_is_down
    ship = Ship.new
    Lota::Keyboard.stub(:down?, ->(key) { key == :right }) { ship.update(0.5) }

    assert_equal 500, ship.x
  end
end
```
<!-- SPDX-SnippetEnd -->

```sh
lota test/engine
```

It prints what Minitest prints, and exits with status 0 when every test passes, and 1 otherwise. Minitest's options go after the folder, as in `lota test/engine --name=/right/`.

## The whole game, by a script

Have a variable of your choosing make the game play itself, print what it found, and quit with a status:

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# main.rb
require "ship"
require "script" if ENV["PLAY_SCRIPT"]

def Lota.load
  @ship = Ship.new
  @script = Script.new(@ship) if ENV["PLAY_SCRIPT"]
end

def Lota.update(dt)
  @ship.update(dt)
  @script&.update
end

def Lota.keypressed(key) = @ship.keypressed(key)
def Lota.draw = @ship.draw
```
<!-- SPDX-SnippetEnd -->

<!-- SPDX-SnippetBegin -->
<!--
  SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
  SPDX-License-Identifier: MIT-0
-->
```ruby
# script.rb
class Script
  def initialize(ship) = (@ship, @frame = ship, 0)

  def update
    @frame += 1
    Lota::Event.push(:keypressed, :space, :space, false) if @frame == 10
    return if @frame < 60

    puts "shots: #{@ship.shots}"
    Lota::Event.quit(@ship.shots == 1 ? 0 : 1)
  end
end
```
<!-- SPDX-SnippetEnd -->

```console
$ PLAY_SCRIPT=1 lota .
shots: 1
```

This one opens the game's window, so it needs a display, as the game does.
