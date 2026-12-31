# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# LeftState fails a test that leaves the engine changed for those after it.
# test/left_state_test.rb checks how it does that.
class LeftEngineStateTest < Minitest::Test
  include NativeHelper

  # A test for the tests here to run, which Minitest doesn't.
  class Leaver < Minitest::Test
    attr_writer :change

    def test_leave = @change.call
  end
  Minitest::Runnable.runnables.delete(Leaver)

  def setup = EngineHelper.open_window

  # Asserts that a test fails, and says what it left, when it sets what
  # +owner+ calls +reader+ to +value+.
  private def assert_left(owner, reader, value)
    writer = :"#{reader.to_s.delete_suffix('?')}="
    found = owner.public_send(reader)
    assert_leaves("#{owner}.#{reader}") { owner.public_send(writer, value) }
  ensure
    owner.public_send(writer, found)
  end

  # Asserts that a test fails, and says that it left +name+ changed, when it
  # makes the block's +change+.
  private def assert_leaves(name, &change)
    leaver = Leaver.new("test_leave")
    leaver.change = change
    result = leaver.run

    refute_predicate result, :passed?
    assert_match(/^#{Regexp.escape(name)} was /, result.failure.message)
  end

  def test_the_window
    assert_leaves("Lota::Window.mode") { Lota::Window.update_mode(320, 200) }
    assert_left(Lota::Window, :title, "Left")
    assert_left(Lota::Window, :display_sleep_enabled?, !Lota::Window.display_sleep_enabled?)
  ensure
    Lota::Window.update_mode(360, 240)
  end

  def test_the_graphics_state
    assert_left(Lota::Graphics, :color, [1, 0, 0, 1])
    assert_left(Lota::Graphics, :line_width, 5)
    assert_left(Lota::Graphics, :font, Lota::Graphics::Font.new(30))
    assert_leaves("Lota::Graphics.stack_depth") { Lota::Graphics.push }
    assert_leaves("Lota::Graphics's transformation") { Lota::Graphics.translate(3, 4) }
  ensure
    Lota::Graphics.pop
  end

  def test_the_keyboard_the_mouse_and_the_joystick
    assert_left(Lota::Keyboard, :key_repeat?, !Lota::Keyboard.key_repeat?)
    assert_left(Lota::Mouse, :visible?, !Lota::Mouse.visible?)
    assert_left(Lota::Mouse, :cursor, Lota::Mouse.system_cursor(:crosshair))
    assert_left(Lota::Joystick, :background_events?, !Lota::Joystick.background_events?)
  end

  # A thread's error is a message too, there before Thread#wait returns.
  def test_the_messages_that_wait_for_the_next_frame
    assert_leaves("Lota::Event's queue") { Lota::Event.quit(3) }
    assert_leaves("Lota::Event's queue") do
      thread = Lota::Thread::Thread.new("nil\n").__send__(:native)
      thread.begin
      thread.finish("boom")
    end
  end

  # A process opens the engine's filesystem once, and gives it one folder
  # for a game's files. A test that does either leaves it so for good.
  def test_the_folder_of_the_games_files
    assert_left_alone("Lota::Filesystem.source", <<~RUBY)
      Native::Filesystem.open
      Native::Filesystem.init($PROGRAM_NAME)
      Native::Filesystem.set_source(__dir__)
    RUBY
  end

  # LÖVE has no way to unset an icon or a gamepad's mapping.
  def test_the_icon_and_the_gamepad_mappings
    assert_left_alone("Lota::Window.icon", <<~RUBY)
      EngineHelper.open_window
      Lota::Window.set_icon(Lota::Image::ImageData.new(1, 1))
    RUBY
    assert_left_alone("Lota::Joystick's gamepad mappings", <<~RUBY)
      EngineHelper.open_window
      Lota::Joystick.load_gamepad_mappings("03000000123400005678000000000000,Lota pad,a:b0,\\n")
    RUBY
  end

  # Asserts that a test whose body is +script+ fails in a process where no
  # other runs, and says that it left +name+ changed.
  private def assert_left_alone(name, script)
    Dir.mktmpdir("lota-left-state-") do |folder|
      file = File.join(folder, "leaver_test.rb")
      File.write(file, <<~RUBY)
        require #{File.expand_path('native_helper', __dir__).dump}
        require #{File.expand_path('../engine_helper', __dir__).dump}
        module Lota
          class LeaverTest < Minitest::Test
            def test_leave
              #{script}
            end
          end
        end
      RUBY
      output, status = ruby_of_its_own(*bundler, file)

      refute_predicate status, :success?, output
      assert_match(/^#{Regexp.escape(name)} was /, output)
    end
  end
end
