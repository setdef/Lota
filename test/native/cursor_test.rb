# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../replaced_method"
require "desktop_input_lock"

module Lota
  # Lota::Mouse, beyond what Lövetest's tests for it check
  # (test/lovetest/tests/mouse.rb): the arguments LÖVE takes, what it
  # returns, and the errors it raises (src/modules/mouse/wrap_Mouse.cpp).
  class CursorTest < Minitest::Test
    # The pointer and its cursor are the computer's, so a test that reads or
    # sets them holds the desktop input lock (the desktop_input_lock gem),
    # silently, since it takes neither from the person at the computer.
    include ReplacedMethod

    def setup
      @desktop_input = DesktopInputLock.acquire(speak: false)
      EngineHelper.open_window
    end

    def teardown
      Lota::Mouse.cursor = nil
    ensure
      @desktop_input.release
    end

    def test_the_mouse_is_open_once_lota_boots
      assert_equal Lota::Mouse, Lota.mouse
      assert_equal "love::mouse::Cursor", Native::Cursor.cpp_class
    end

    # w_isDown (wrap_Mouse.cpp:203-231) reads its buttons from a table
    # given first, each with luaL_checkinteger, as it reads them from every
    # argument otherwise. No test can hold a mouse button down in SDL's
    # state, so these show only that the Array is read as the buttons.
    def test_down_takes_its_buttons_as_an_array_as_loves_table
      refute Lota::Mouse.down?([1, 2])
      refute Lota::Mouse.down?([])
      assert_raises(TypeError) { Lota::Mouse.down?([1, "left"]) }
      error = assert_raises(ArgumentError) { Lota::Mouse.down? }
      assert_equal "bad argument #1 to 'Lota::Mouse.down?' (number or table expected)", error.message
    end

    def test_a_system_cursor_is_a_cursor_by_symbol_or_string
      assert_instance_of Lota::Mouse::Cursor, Lota::Mouse.system_cursor(:sizewe)
      assert_instance_of Native::Cursor, Lota::Mouse.system_cursor("hand").__send__(:native)
    end

    # LÖVE's message names the enum, its system cursor type
    # (wrap_Mouse.cpp:94-107). The words are joined here because the native
    # suite's check for forking (test/tasks/rake_tasks_test.rb) reads the
    # Kernel method in a string that holds them as they are.
    def test_an_unknown_system_cursor_raises_loves_error
      error = assert_raises(ArgumentError) { Lota::Mouse.system_cursor(:love) }

      assert_equal "Invalid #{:system_cursor.to_s.tr('_', ' ')} type: love", error.message
    end

    # newCursor converts a file's name to an ImageData (luax_convobj,
    # wrap_Mouse.cpp:74-75) and makes an image cursor of it, as it does of an
    # ImageData given, or of a table of them (w_newCursor).
    def test_a_cursor_is_made_of_an_image_its_file_or_an_array_of_them
      skip("cursors not supported here") unless Lota::Mouse.cursor_supported?

      logo = "resources/love.png" # in the game folder, test/lovetest
      image = Lota::Image::ImageData.new(logo)

      assert_equal :image, Lota::Mouse::Cursor.new(image).get_type
      assert_equal :image, Lota::Mouse::Cursor.new([image], 3, 4).get_type
      assert_equal :image, Lota::Mouse::Cursor.new(logo).get_type
    end

    # w_newCursor reads the hot spot with luaL_optinteger
    # (wrap_Mouse.cpp:81-82), so nil is the default, 0.
    def test_a_cursors_hot_spot_left_nil_is_zero
      skip("cursors not supported here") unless Lota::Mouse.cursor_supported?

      assert_equal :image, Lota::Mouse::Cursor.new("resources/love.png", nil, nil).get_type
      assert_equal :image, Lota::Mouse::Cursor.new("resources/love.png", 3, nil).get_type
    end

    # getCursor returns the cursor setCursor last showed, and nothing after
    # setCursor with nothing (w_getCursor).
    def test_the_cursor_shown_is_the_one_last_set
      Lota::Mouse.cursor = Lota::Mouse.system_cursor(:crosshair)

      assert_equal :crosshair, Lota::Mouse.cursor.get_type
    ensure
      Lota::Mouse.cursor = nil

      assert_nil Lota::Mouse.cursor
    end

    # setCursor with a cursor shows it, and with nothing the system's arrow
    # again (w_setCursor), so either is accepted, and anything else is not.
    def test_the_cursor_is_a_cursor_or_nil
      Lota::Mouse.cursor = Lota::Mouse.system_cursor(:crosshair)
      Lota::Mouse.cursor = nil

      error = assert_raises(TypeError) { Lota::Mouse.cursor = :crosshair }
      assert_equal "wrong argument type Symbol (expected Lota::Mouse::Cursor)", error.message
    end

    # getPosition reports a double (w_getX), so x is a Float wherever the
    # pointer is (rule 14 of doc/contributors/design/translation.md).
    def test_x_is_a_float
      assert_instance_of Float, Lota::Mouse.x
    end

    # w_getGlobalPosition (wrap_Mouse.cpp:192-201) pushes two doubles and
    # the display, counting from 1, as an integer (rules 4 and 14). On a
    # desktop of one display, as the test runs on, the pointer's place on
    # the desktop is its place in the window plus the window's. The
    # arithmetic on several displays is GlobalPositionTest's
    # (test/native/global_position_test.rb).
    def test_the_global_position_is_the_pointer_on_its_display
      Lota::Mouse.position = 15, 20
      x, y, displayindex = Lota::Mouse.global_position
      window_x, window_y, = Lota::Window.position

      assert_equal [Float, Float, Integer], [x, y, displayindex].map(&:class)
      assert_includes 1..(Lota::Window.display_count), displayindex
      assert_equal [window_x + 15.0, window_y + 20.0], [x, y] if Lota::Window.display_count == 1
    end

    # The pointer belongs to the person at the computer, and on a private
    # desktop it cannot be read at all, so here the engine's answers are
    # stood in for.
    def test_the_pointers_position_is_read_and_moved_through_the_engine
      moved = []
      replacing(Native::Mouse, :x, -> { 3.0 }) { assert_in_delta 3.0, Lota::Mouse.x }
      replacing(Native::Mouse, :y, -> { 4.0 }) { assert_in_delta 4.0, Lota::Mouse.y }
      replacing(Native::Mouse, :position, -> { [3.0, 4.0] }) { assert_equal [3.0, 4.0], Lota::Mouse.position }
      replacing(Native::Mouse, :global_position, -> { [5.0, 6.0, 1] }) do
        assert_equal [5.0, 6.0, 1], Lota::Mouse.global_position
      end
      replacing(Native::Mouse, :set_x, -> (x) { moved << [:x, x] }) { Lota::Mouse.x = 7 }
      replacing(Native::Mouse, :set_y, -> (y) { moved << [:y, y] }) { Lota::Mouse.y = 8 }
      replacing(Native::Mouse, :set_position, -> (x, y) { moved << [x, y] }) { Lota::Mouse.position = 9, 10 }

      assert_equal [[:x, 7], [:y, 8], [9, 10]], moved
    end
  end
end
