# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../callback_helper"
require_relative "../replaced_method"
require "desktop_input_lock"

module Lota
  # Lota.errorhandler, translated from love.errorhandler
  # (vendor/love/src/modules/love/callbacks.lua:221-349), in this process's
  # window. No published LÖVE game crashes on purpose, and the Lua side of a
  # parity test must not be written for it, so these tests check the
  # translation against the lines of callbacks.lua each cites: what it
  # prints, the text it shows and copies, where and in what colors it draws
  # it, and how its frame answers the player.
  class ErrorHandlerTest < Minitest::Test
    include CallbackHelper
    include ReplacedMethod

    ESCAPE = 41
    LCTRL = 224

    # +text+ as the clipboard gives it back: on Windows, SDL puts a carriage
    # return before each line feed it copies (SDL 3.4.10,
    # src/video/windows/SDL_windowsclipboard.c:215-248, WIN_SetClipboardText)
    # and reads the text back as Windows holds it, as LÖVE's own
    # love.system.getClipboardText does.
    def copied(text)
      TestHome::WINDOWS ? text.gsub("\n", "\r\n") : text
    end

    # An error raised in a game's update, with the backtrace Lota's loop
    # gives one: the game's frame, Lota's callbacks.rb and boot.rb, and the
    # lota executable.
    def error(message = "boom")
      RuntimeError.new(message).tap do |error|
        error.set_backtrace([
          "/game/main.rb:3:in 'Lota.update'",
          "/lota/lib/lota/callbacks.rb:56:in 'Lota::Callbacks.call'",
          "/lota/lib/lota/boot_sequence.rb:119:in 'Lota::BootSequence#call'",
          "/lota/lib/lota/boot.rb:119:in 'Lota::Boot#call'",
          "/lota/exe/lota:5:in '<main>'",
        ])
      end
    end

    # The window opens first, so that CallbackHelper takes away the
    # Lota.errorhandler test/lovetest/conf.rb defines when it boots.
    def setup
      EngineHelper.open_window
      @deprecation_notices = EngineHelper.hide_deprecation_notices
      super
      Lota::Event.pump
      Lota::Event.clear
      @font = Lota::Graphics.font
      @default_filter = Lota::Graphics.default_filter
      @line_style = Lota::Graphics.line_style
    end

    # The handler resets the drawing state (line 258); the tests that share
    # this process expect what Lövetest's love.load set.
    def teardown
      LotaNativeTest.hold(LCTRL, false)
      Lota::Event.clear
      Lota::Graphics.reset
      Lota::Graphics.font = @font
      Lota::Graphics.default_filter = @default_filter
      Lota::Graphics.line_style = @line_style
      Lota::Graphics.line_width = 1
      EngineHelper.show_deprecation_notices(@deprecation_notices)
      super
    end

    # The handler and its first frame, with what the handler printed.
    def handled(error = self.error)
      frame = nil
      out, = capture_io { frame = Lota.errorhandler(error) }
      [frame, out]
    end

    # error_printer (lines 217-219 and 224): "Error: ", the error, and the traceback
    # without its last line.
    def test_the_handler_prints_the_error_and_its_traceback_without_the_last_frame
      _, out = handled

      assert_equal <<~OUT, out
        Error: /game/main.rb:3:in 'Lota.update': boom (RuntimeError)
        stack traceback:
        \t/game/main.rb:3:in 'Lota.update'
        \t/lota/lib/lota/callbacks.rb:56:in 'Lota::Callbacks.call'
        \t/lota/lib/lota/boot_sequence.rb:119:in 'Lota::BootSequence#call'
        \t/lota/lib/lota/boot.rb:119:in 'Lota::Boot#call'
      OUT
    end

    # Lines 263-293: "Error", the message, and the traceback under
    # "Traceback", without boot.rb's frames and without tabs, which Ctrl+C
    # copies (lines 304-309 and 324-325).
    #
    # The clipboard is the computer's, and the gate's other checks run this
    # test and Lövetest's clipboard tests at the same time
    # (test/lovetest/tests/system.rb), so each test here that writes it and
    # reads it back holds the desktop input lock (the desktop_input_lock gem),
    # silently, from the one to the other.
    def test_ctrl_c_copies_the_error_and_its_traceback
      DesktopInputLock.hold(speak: false) do
        frame, = handled
        LotaNativeTest.hold(LCTRL, true)
        LotaNativeTest.press_key(LotaNativeTest.scancode("c".ord), true)

        assert_nil frame.call
        assert_equal copied("Error\n\n/game/main.rb:3:in 'Lota.update': boom (RuntimeError)\n\n\nTraceback\n\n" \
          "/game/main.rb:3:in 'Lota.update'\n/lota/lib/lota/callbacks.rb:56:in 'Lota::Callbacks.call'\n" \
          "/lota/exe/lota:5:in '<main>'"), Lota::System.clipboard_text
      end
    end

    # c without Ctrl copies nothing (line 324).
    def test_c_alone_copies_nothing
      DesktopInputLock.hold(speak: false) do
        Lota::System.clipboard_text = "before"
        frame, = handled
        LotaNativeTest.press_key(LotaNativeTest.scancode("c".ord), true)

        assert_nil frame.call
        assert_equal "before", Lota::System.clipboard_text
      end
    end

    # Lines 267-280: bytes that start no UTF-8 character are dropped, and a
    # line says so.
    def test_an_error_whose_text_is_not_utf8_is_shown_without_its_stray_bytes
      DesktopInputLock.hold(speak: false) do
        frame, = handled(error("bad \xFF byte".b))
        LotaNativeTest.hold(LCTRL, true)
        LotaNativeTest.press_key(LotaNativeTest.scancode("c".ord), true)
        frame.call

        assert Lota::System.clipboard_text.start_with?(copied("Error\n\n/game/main.rb:3:in 'Lota.update': bad  byte " \
          "(RuntimeError)\nInvalid UTF-8 string in error message.\n\n\nTraceback\n\n")), Lota::System.clipboard_text
      end
    end

    # Lines 318-323: Escape and a quit end the screen, a quit
    # with its own status or 1.
    def test_escape_ends_the_screen_with_1
      frame, = handled
      LotaNativeTest.press_key(ESCAPE, true)

      assert_equal 1, frame.call
    end

    def test_a_quit_ends_the_screen_with_its_status_or_1
      frame, = handled
      Lota::Event.quit(4)

      assert_equal 4, frame.call

      Lota::Event.quit

      assert_equal 1, frame.call
    end

    # Line 321, return a or 1, b: the screen returns a quit's second value
    # beside its status.
    def test_a_quit_with_a_second_value_ends_the_screen_with_both
      frame, = handled
      Lota::Event.quit(nil, "level 2")

      assert_equal [1, "level 2"], frame.call
    end

    # Lines 318-320: "Also handle restart args", so a restart asked of the
    # error screen restarts the game with its value.
    def test_a_restart_ends_the_screen_with_restart_and_its_value
      frame, = handled
      Lota::Event.restart(:again)

      assert_equal ["restart", "again"], frame.call
    end

    # Lines 296-302 and 342-346: each frame clears the window to LÖVE's blue
    # and prints the text in white from (60, 60), then sleeps.
    def test_the_frame_draws_the_text_in_white_on_loves_blue_from_60_60
      frame, = handled
      frames = []
      Native::Graphics.capture_screenshot(-> (image) { frames << Lota::Image::ImageData.__send__(:from_native, image) })

      assert_nil frame.call
      image = frames.fetch(0)
      blue = [89 / 255.0, 157 / 255.0, 220 / 255.0, 1.0]
      [[0, 0], [59, 59], [image.width - 1, image.height - 1]].each do |x, y|
        image.pixel(x, y).zip(blue).each { |actual, expected| assert_in_delta expected, actual, 0.5 / 255 }
      end
      text = (60...80).flat_map { |y| (60...110).map { |x| image.pixel(x, y) } }

      assert(text.any? { |r, g, b, _a| [r, g, b].all? { |component| component > 0.99 } }, "the word Error in white")
    end

    # Lines 241-261: the mouse is shown and set free, and the
    # drawing state reset, before the screen draws in a font of 15 pixels.
    # It holds the desktop input lock (the desktop_input_lock gem), silently,
    # for the pointer, which it hides and frees.
    def test_the_handler_resets_the_mouse_and_the_drawing_state
      DesktopInputLock.hold(speak: false) { reset_mouse_and_drawing_state }
    end

    def reset_mouse_and_drawing_state
      Lota::Mouse.visible = false
      Lota::Graphics.color = 1, 0, 0, 0.5
      Lota::Graphics.line_width = 3
      handled

      assert_predicate Lota::Mouse, :visible?
      refute_predicate Lota::Mouse, :grabbed?
      refute Lota::Mouse.relative_mode
      assert_equal [1.0, 1.0, 1.0, 1.0], Lota::Graphics.color
      assert_in_delta 1.0, Lota::Graphics.line_width
      assert_equal :smooth, Lota::Graphics.line_style
    end

    # boot.lua calls love.errorhandler, or love.errhand only without it
    # (boot.lua:476), and love.errhand is the same handler
    # (callbacks.lua:351-352).
    def test_errhand_is_the_same_handler
      errhand = Lota::DefaultCallbacks.instance_method(:errhand)

      assert_equal :errorhandler, errhand.original_name
      assert_equal Lota::DefaultCallbacks.instance_method(:errorhandler), errhand
    end

    # Runs the block with each of the engine's +modules+ as one the settings
    # turned off.
    def without(*modules, &)
      return yield if modules.empty?

      first, *rest = modules
      replacing(Native.const_get(first), :open?, -> { false }) { without(*rest, &) }
    end

    def test_the_handler_given_only_a_message_prints_where_it_was_called
      _, out = handled("lost")

      assert out.start_with?("Error: lost\nstack traceback:\n"), out
      assert_includes out, __FILE__
    end

    def test_without_the_window_module_the_handler_only_prints
      without(:Window) do
        frame, out = handled

        assert_nil frame
        assert_includes out, "boom"
      end
    end

    # callbacks.lua:230-244: with no window yet, the handler opens one of 800
    # by 600, and where it can't, shows the error in a dialog.
    def test_with_no_window_yet_the_handler_opens_one_or_shows_a_dialog
      modes = []
      replacing(Lota::Graphics, :created?, -> { false }) do
        replacing(Lota::Window, :set_mode, -> (*size) { modes << size }) do
          assert_respond_to handled.first, :call
        end
        assert_equal [[800, 600]], modes

        shown = []
        replacing(Native::Window, :show_message_box, -> (*arguments) { shown << arguments.first(2) }) do
          replacing(Lota::Window, :set_mode, -> (*) { raise "no window here" }) { assert_nil handled.first }
          without(:Graphics) { assert_nil handled.first }
        end
        assert_equal [["Initialization error", "/game/main.rb:3:in 'Lota.update': boom (RuntimeError)"]] * 2, shown
      end
    end

    # The handler leaves alone what the settings turned off, and a mouse
    # with no cursors.
    def test_the_handler_runs_without_the_modules_the_settings_turn_off
      replacing(Lota::Mouse, :cursor_supported?, -> { false }) { assert_respond_to handled.first, :call }
      without(:Mouse, :Joystick, :Audio, :System, :Timer) do
        frame, = handled

        assert_nil frame.call
      end
    end

    def test_a_window_that_is_not_drawn_is_left_alone
      frame, = handled
      replacing(Lota::Graphics, :active?, -> { false }) do
        replacing(Lota::Graphics, :present, -> { flunk "presented" }) { assert_nil frame.call }
      end
    end

    # Runs the block and returns what it put on the clipboard, without
    # touching the computer's.
    def copying
      copied = []
      replacing(Native::System, :set_clipboard_text, -> (text) { copied << text }) { yield }
      copied
    end

    def test_ctrl_c_hands_the_text_to_the_clipboard
      frame, = handled
      copied = copying do
        replacing(Lota::Keyboard, :down?, -> (*) { true }) do
          Lota::Event.push(:keypressed, "c", "c", false)

          assert_nil frame.call
        end
      end

      assert_equal 1, copied.size
      assert copied.first.start_with?("Error\n\n/game/main.rb:3"), copied.first
    end

    # Answers the dialog a tap shows with +answer+, and returns its title and
    # buttons, what the frame returned, and what was copied.
    def tap(answer, title: "Game of Cards")
      frame, = handled
      shown = result = nil
      copied = copying do
        replacing(Lota::Window, :title, -> { title }) do
          box = -> (heading, _message, buttons) do
            shown = [heading, buttons]
            answer
          end
          replacing(Native::Window, :show_message_box_with_buttons, box) do
            Lota::Event.push(:touchpressed, nil, 0, 0, 0, 0, 1, :touch, false)
            result = frame.call
          end
        end
      end
      [shown, result, copied.size]
    end

    # callbacks.lua:326-340: a tap asks whether to quit, naming the game,
    # and offers to copy the error.
    def test_a_tap_asks_whether_to_quit_and_offers_to_copy_the_error
      buttons = ["OK", "Cancel", "Copy to clipboard"]

      assert_equal [["Quit Game of Cards?", buttons], 1, 0], tap(1)
      assert_equal [["Quit Game of Cards?", buttons], nil, 0], tap(2)
      assert_equal [["Quit Game of Cards?", buttons], nil, 1], tap(3)
      assert_equal "Quit Game?", tap(2, title: "Untitled").first.first
      assert_equal "Quit Game?", tap(2, title: "").first.first
      without(:System) { assert_equal ["OK", "Cancel"], tap(2).first.last }
    end

    def test_ctrl_c_copies_nothing_without_the_system_module
      frame, = handled
      copied = copying do
        replacing(Lota::Keyboard, :down?, -> (*) { true }) do
          without(:System) do
            Lota::Event.push(:keypressed, "c", "c", false)

            assert_nil frame.call
          end
        end
      end

      assert_empty copied
    end

    # The same as test_an_error_whose_text_is_not_utf8_is_shown_without_its_stray_bytes,
    # without the computer's clipboard.
    def test_stray_bytes_are_left_out_of_the_text_handed_to_the_clipboard
      frame, = handled(error("bad \xFF byte".b))
      copied = copying do
        replacing(Lota::Keyboard, :down?, -> (*) { true }) do
          Lota::Event.push(:keypressed, "c", "c", false)
          frame.call
        end
      end

      assert_includes copied.fetch(0), "bad  byte (RuntimeError)\nInvalid UTF-8 string in error message."
    end
  end
end
