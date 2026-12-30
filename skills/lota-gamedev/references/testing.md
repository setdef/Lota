# Testing a Lota game

## What can run without a window

Keep rules, scoring, layout math, and state machines in plain Ruby classes that
never call Lota, and test them with Minitest, which goes in the game's
`Gemfile`. Run the tests with `bundle exec`, on the Ruby that installs the
game's gems, which is the same build as Lota's. That is most of a game, and it
needs no display. `require "lota"` fails there: Lota exists only in a game
that `lota` runs.

## What calls Lota

Test the few classes that call Lota inside Lota, with a second game whose
`Lota.load` runs the tests. It opens no window unless they draw, so it runs
where there is no display. In `test/engine`, put a `Gemfile` that says
`eval_gemfile "../../Gemfile"`, a `conf.rb` that sets `t.modules.window` and
`t.modules.graphics` to `false`, the tests, and this `main.rb`:

```ruby
require "minitest" # not minitest/autorun, which runs tests after the window has closed

GAME = File.expand_path("../..", __dir__)
$LOAD_PATH.unshift(GAME)                   # the game's Ruby files
Lota::Filesystem.mount_full_path(GAME, "") # and its assets
Dir[File.join(__dir__, "*_test.rb")].each { |file| require file }

def Lota.load(arguments) # frozen, and Minitest changes the array it is given
  Lota::Event.quit(Minitest.run(arguments.dup) ? 0 : 1)
end
```

`lota test/engine` prints Minitest's report, and exits with status 0 when every
test passes, and 1 otherwise. Stub what a test needs from Lota, as in
`Lota::Keyboard.stub(:down?, true) { ... }`, with the gem `minitest-mock`.
[Testing a game](https://github.com/setdef/Lota/blob/trunk/doc/guide/testing.md)
has whole examples, with a script that plays the game.

## What needs a window

Drawing needs a real window: SDL's offscreen mode cannot make a Metal or OpenGL
context on macOS. On Linux use a display (Xvfb with Mesa is what Lota's own CI
uses). Write an end-to-end smoke mode into the game: an environment variable
that makes it quit by itself after a few seconds with status 0, print one
identifying line, and save a frame:

```ruby
Lota::Graphics.capture_screenshot("frame.png") # written to Lota::Filesystem.save_directory
```

`capture_screenshot` reads the game's own next frame, so it needs no desktop
focus and is not skewed by other windows.

## Never disturb the person at the computer

A test must not imitate or block the person's mouse or keyboard. Windows a test
opens should stay in the background; Lota's tests set SDL's hints
`SDL_MAC_BACKGROUND_APP=1`, `SDL_WINDOW_ACTIVATE_WHEN_SHOWN=0`, and
`SDL_WINDOW_ACTIVATE_WHEN_RAISED=0` in the environment of anything they start.
A step that truly needs the keyboard, pointer, or focus should hold
`desktop_input_lock` ([github.com/setdef/DesktopInputLock](https://github.com/setdef/DesktopInputLock)):
`DesktopInputLock.hold(speak: true) { ... }`, which asks the person aloud and
with a banner to step away, and waits for any other process that holds it.

## Evidence to gather and what it can and cannot show

A CI runner has no GPU and no audio device: it can show that the game starts,
draws with software rendering, saves, and exits. It cannot show real GPU
behavior, real audio output, touch on a real screen, a gamepad, or performance.
Say which you proved; do not claim a real-device result from a runner.
