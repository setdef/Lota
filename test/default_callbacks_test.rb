# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
require_relative "fake_engine"

module Lota
  # What Lota.run, Lota.threaderror, and Lota.errorhandler ask of the engine
  # and of a game, which is what love.run, love.threaderror, and
  # love.errorhandler ask (vendor/love/src/modules/love/callbacks.lua:169-349).
  # FakeEngine answers for the engine, so these open no window, which
  # test/native/error_handler_test.rb does.
  class DefaultCallbacksTest < Minitest::Test
    include CallbackHelper
    include FakeEngine

    ERROR = RuntimeError.new("boom").tap { |error| error.set_backtrace(["/game/main.rb:3:in 'Lota.update'"]) }.freeze
    TEXT = "Error\n\n/game/main.rb:3:in 'Lota.update': boom (RuntimeError)\n\n\nTraceback\n\n/game/main.rb:3:in 'Lota.update'"
    HINT = "\n\nPress Ctrl+C or tap to copy this error"

    def setup
      super
      @events = []
    end

    # What the fakes answer, unless a test gives +answers+ of its own.
    def answers(given = {})
      {
        "Window.open?" => true,
        "Graphics.open?" => true,
        "Event.open?" => true,
        "Timer.open?" => true,
        "Mouse.open?" => true,
        "Joystick.open?" => true,
        "Audio.open?" => true,
        "System.open?" => true,
        "created?" => true,
        "window_open?" => true,
        "active?" => true,
        "cursor_supported?" => true,
        "set_mode" => true,
        "step" => 0.5,
        "background_color" => [0.1, 0.2, 0.3, 1.0],
        "width" => 800,
        "Font.new" => "a font",
        "title" => "Cards",
        "down?" => true,
        "joysticks" => [],
        "poll" => -> { @events.shift },
      }.merge(given)
    end

    def engine_fakes
      native = Native
      opened = %i[Window Graphics Event Timer Mouse Joystick Audio System].map { |name| [native.const_get(name), :open?, "#{name}.open?"] }
      opened +
        named(Graphics, nil, :created?, :active?, :origin, :clear, :present, :background_color, :reset, :font=, :color=, :printf, :width) +
        named(Window, nil, :set_mode, :title) + named(Mouse, nil, :visible=, :grabbed=, :set_relative_mode, :cursor_supported?, :cursor=) +
        named(Timer, nil, :step, :sleep) + named(Joystick, nil, :joysticks) +
        named(native::Window, nil, :show_message_box, :show_message_box_with_buttons) +
        [
          [Window, :open?, "window_open?"],
          [Graphics::Font, :new, "Font.new"],
          [Audio, :stop, "stop"],
          [System, :clipboard_text=, "clipboard_text="],
          [Keyboard, :down?, "down?"],
          [Event, :pump, "pump"],
          [native::Event, :poll, "poll"],
        ]
    end

    # The names of +calls+ but those that only ask what is open.
    def names(calls) = calls.map(&:first).grep_v(/open\?|poll/)

    # The arguments of each call recorded as +name+.
    def asked(calls, name) = calls.filter_map { |called, *arguments| arguments if called == name }

    # What Lota.run asks while it starts and runs one frame, for a game with
    # load, update, and draw.
    def a_frame(given = {})
      callbacks = %i[load update draw].map { |name| [Lota, name, name.to_s] }
      with_fakes(engine_fakes + callbacks, answers(given)) { assert_nil Lota.run.call }
    end

    # callbacks.lua:170-211
    def test_a_frame_is_loves
      calls = a_frame

      assert_equal %w[load step pump step update active? origin background_color clear draw present sleep], names(calls)
      assert_equal [[0.5]], asked(calls, "update")
      assert_equal [[0.1, 0.2, 0.3, 1.0]], asked(calls, "clear")
      assert_equal [[0.001]], asked(calls, "sleep")
    end

    def test_a_frame_without_the_timer_passes_update_0
      calls = a_frame("Timer.open?" => false, "Event.open?" => false)

      assert_equal %w[load update active? origin background_color clear draw present], names(calls)
      assert_equal [[0]], asked(calls, "update")
    end

    def test_a_frame_draws_only_on_an_open_and_active_graphics_module
      [{ "Graphics.open?" => false }, { "active?" => false }].each do |closed|
        refute_includes names(a_frame(closed)), "draw", closed.inspect
      end
    end

    # callbacks.lua:213-215
    def test_a_threads_error_is_raised_with_the_thread_and_its_text
      error = assert_raises(RuntimeError) { Lota.threaderror("a thread", "fell") }

      assert_equal "Thread error (a thread)\n\nfell", error.message
    end

    # The error handler, and +frames+ of its screen, for ERROR.
    def handled(given = {}, frames: 1)
      results = []
      calls = nil
      capture_io do
        calls = with_fakes(engine_fakes, answers(given)) do
          screen = Lota.errorhandler(ERROR)
          frames.times { results << screen.call } if screen
          results << screen unless screen
        end
      end
      [calls, results]
    end

    # callbacks.lua:246-266 and 296-302, and 342-346.
    def test_the_error_screen_resets_the_game_and_draws_the_error
      calls, results = handled

      assert_equal %w[
        created?
        visible=
        grabbed=
        set_relative_mode
        cursor_supported?
        cursor=
        joysticks
        stop
        reset
        Font.new
        font=
        color=
        origin
        pump
        active?
        clear
        printf
        width
        present
        sleep
      ].sort, names(calls).sort
      assert_equal %w[reset Font.new font= color= origin], names(calls)[names(calls).index("reset"), 5]
      assert_equal [[true]], asked(calls, "visible=")
      assert_equal [[false]], asked(calls, "grabbed=")
      assert_equal [[false]], asked(calls, "set_relative_mode")
      assert_equal [[nil]], asked(calls, "cursor=")
      assert_equal [[15]], asked(calls, "Font.new")
      assert_equal [["a font"]], asked(calls, "font=")
      assert_equal [[1, 1, 1]], asked(calls, "color=").map(&:flatten)
      assert_equal [[89 / 255.0, 157 / 255.0, 220 / 255.0]], asked(calls, "clear")
      assert_equal [["#{TEXT}#{HINT}", 60, 60, 740]], asked(calls, "printf")
      assert_equal [[0.1]], asked(calls, "pump")
      assert_equal [[0.001]], asked(calls, "sleep")
      assert_equal [nil], results
    end

    # callbacks.lua:246-266
    def test_the_error_screen_leaves_alone_what_the_game_turned_off
      calls, = handled({ "Mouse.open?" => false, "Joystick.open?" => false, "Audio.open?" => false, "Timer.open?" => false, "System.open?" => false })

      %w[visible= cursor= joysticks stop sleep].each { |name| refute_includes names(calls), name }
      assert_equal [TEXT], asked(calls, "printf").map(&:first)
    end

    def test_a_mouse_without_cursors_keeps_its_cursor
      calls, = handled({ "cursor_supported?" => false })

      refute_includes names(calls), "cursor="
    end

    # callbacks.lua:255-260
    def test_every_joystick_stops_vibrating
      stopped = []
      joystick = ::Object.new
      joystick.define_singleton_method(:set_vibration) { |*speeds| stopped << speeds }
      handled({ "joysticks" => [joystick] })

      assert_equal [[]], stopped
    end

    def test_a_window_that_is_not_drawn_gets_no_picture
      calls, = handled({ "active?" => false })

      refute_includes names(calls), "printf"
    end

    # callbacks.lua:230-244: with any of the four missing, the handler opens
    # a window of 800 by 600.
    def test_a_missing_window_is_opened_at_800_by_600
      [{ "created?" => false }, { "window_open?" => false }].each do |missing|
        calls, results = handled(missing)

        assert_equal [[800, 600]], asked(calls, "set_mode"), missing.inspect
        assert_empty asked(calls, "show_message_box")
        assert_equal [nil], results
      end
    end

    def test_a_window_that_cannot_open_leaves_a_dialog_with_the_error
      box = [["Initialization error", "/game/main.rb:3:in 'Lota.update': boom (RuntimeError)", "error", false]]
      [
        { "created?" => false, "set_mode" => false },
        { "window_open?" => false, "set_mode" => -> (*) { raise "no window here" } },
        { "Graphics.open?" => false },
        { "Event.open?" => false },
      ].each do |missing|
        calls, results = handled(missing)

        assert_equal box, asked(calls, "show_message_box"), missing.keys.inspect
        refute_includes names(calls), "reset"
        assert_equal [nil], results
      end
      assert_empty asked(handled({ "Graphics.open?" => false }).first, "set_mode")
      assert_empty asked(handled({ "Event.open?" => false }).first, "set_mode")
    end

    # callbacks.lua:314-324
    def test_the_error_screen_answers_escape_and_quit_alone
      @events = [["keyreleased", "escape", "escape"], ["textinput", "c"], ["keypressed", "a", "a", false]]
      calls, results = handled

      assert_equal [nil], results
      assert_empty asked(calls, "clipboard_text=")
      assert_empty asked(calls, "show_message_box_with_buttons")

      @events = [["keypressed", "escape", "escape", false]]

      assert_equal [1], handled.last
    end

    # callbacks.lua:322-323
    def test_ctrl_and_c_copy_the_error_and_the_screen_says_so
      @events = [["keyreleased", "c", "c"], ["keypressed", "c", "c", false]]
      calls, = handled(frames: 2)

      assert_equal [[:lctrl, :rctrl]], asked(calls, "down?")
      assert_equal [[TEXT]], asked(calls, "clipboard_text=")
      assert_equal "#{TEXT}#{HINT}\nCopied to clipboard!", asked(calls, "printf").last.first
    end

    def test_c_alone_copies_nothing
      @events = [["keypressed", "c", "c", false]]
      calls, = handled({ "down?" => false })

      assert_empty asked(calls, "clipboard_text=")
    end

    # callbacks.lua:324-340
    def test_a_tap_asks_whether_to_quit
      @events = [["touchpressed", nil, 0.0, 0.0, 0.0, 0.0, 1.0, "touch", false]]
      calls, = handled({ "show_message_box_with_buttons" => 2 })

      assert_equal [["Quit Cards?", "", ["OK", "Cancel", "Copy to clipboard"]]], asked(calls, "show_message_box_with_buttons")
    end
  end
end
