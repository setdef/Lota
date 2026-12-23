# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# A nil that a game writes is an argument, where LÖVE counts its arguments
# with lua_gettop or asks whether there is one with lua_isnone (rule 46 of
# doc/contributors/design/translation.md).
class WrittenNilTest < Minitest::Test
  Graphics = Lota::Graphics

  def setup
    EngineHelper.open_window
  end

  def teardown
    Graphics.color_mask = nil
    Graphics.stencil_state = nil
    Lota::Keyboard.text_input = false
  end

  # w_setColorMask (wrap_Graphics.cpp:2612-2636): one argument is every
  # channel, and a nil first is all of them, whatever follows it.
  def test_a_color_mask_of_several_values_needs_each
    Graphics.color_mask = false
    assert_equal [false] * 4, Graphics.color_mask

    assert_raises(TypeError) { Graphics.color_mask = true, nil, nil, nil }
    assert_equal [false] * 4, Graphics.color_mask
    Graphics.color_mask = nil, nil, nil, nil
    assert_equal [true] * 4, Graphics.color_mask
  end

  # w_setStencilMode and w_setStencilState (lines 634-691) reset only for
  # one nil or nothing.
  def test_a_stencil_setting_resets_for_one_nil_alone
    Graphics.stencil_state = :keep, :equal, 1

    assert_raises(TypeError) { Graphics.stencil_state = nil, nil }
    assert_raises(TypeError) { Graphics.stencil_mode = nil, nil }
    assert_equal :equal, Graphics.stencil_state[1]
    Graphics.stencil_state = nil
    assert_equal :always, Graphics.stencil_state[1]
  end

  # w_setTextInput (wrap_Keyboard.cpp:166-182).
  def test_text_input_with_an_area_needs_its_numbers
    error = assert_raises(TypeError) { Lota::Keyboard.text_input = true, nil, nil, nil, nil }

    assert_equal "bad argument to 'Lota::Keyboard.text_input=' (number expected, got nil)", error.message
    refute_predicate Lota::Keyboard, :text_input?
  end

  # w_stop and w_pause (wrap_Audio.cpp:168-215).
  def test_stopping_or_pausing_nil_stops_nothing
    assert_raises(TypeError) { Lota::Audio.stop(nil) }
    assert_raises(TypeError) { Lota::Audio.pause(nil) }
  end

  # w_newRasterizer (wrap_Font.cpp:38-65), which newFont calls too.
  def test_a_font_from_nil_is_not_the_default_font
    assert_raises(TypeError) { Graphics::Font.new(nil) }
    assert_raises(TypeError) { Graphics::Font.new(nil, 12) }
    assert_raises(TypeError) { Lota::Font::Rasterizer.new(nil, 12) }
    assert_raises(TypeError) { Lota::Font::TrueTypeRasterizer.new(nil) }
  end

  # w_updateMode (wrap_Window.cpp:153-177) raises given nothing, and takes a
  # nil for no settings.
  def test_updating_the_window_with_nil_changes_nothing
    size = Lota::Window.mode.first(2)

    assert Lota::Window.update_mode(nil)
    assert_equal size, Lota::Window.mode.first(2)
    assert_raises(RuntimeError) { Lota::Window.update_mode }
  end
end
