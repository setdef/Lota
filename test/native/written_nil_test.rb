# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# A nil that a game writes is an argument, where LÖVE counts its arguments
# with lua_gettop or asks whether there is one with lua_isnone, and is the
# same as nothing where LÖVE asks lua_isnoneornil (rule 46 of
# doc/contributors/design/translation.md).
class WrittenNilTest < Minitest::Test
  include NativeHelper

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

  # luax_checktexturesettings' callers (wrap_Graphics.cpp:953-1250) read no
  # settings where lua_isnoneornil finds none.
  def test_a_nil_where_a_textures_settings_go_is_no_settings
    image = Lota::Image::ImageData.new(4, 4)

    [Graphics::Image, Graphics::Texture].each { |factory| assert_equal [4, 4], factory.new(image, nil).dimensions }
    assert_equal [4, 4], Graphics::CubeTexture.new(4, nil, nil).dimensions
    assert_equal 2, Graphics::ArrayImage.new(4, 4, 2, nil).layer_count
    assert_equal 2, Graphics::Canvas.new(4, 4, 2, nil).layer_count
    assert_raises(ArgumentError) { Graphics::Image.new(image, 1) }
    assert_raises(ArgumentError) { Graphics::ArrayImage.new(4, 4, 2, 1) }
  end

  # w_Source_setFilter (wrap_Source.cpp:355-362) clears the filter.
  def test_a_nil_filter_clears_a_sources_filter
    source = Lota::Audio::Source.new(Lota::Sound::SoundData.new(64, 44_100, 16, 1))
    source.set_filter(type: :lowpass)

    assert source.set_filter(nil)
    assert_nil source.filter
    assert_raises(ArgumentError) { source.set_filter(1) }
    assert_raises(ArgumentError) { source.set_filter(nil, type: :lowpass) }
  end

  # w_Quad_setViewport (wrap_Quad.cpp:36-50) reads the texture's size only
  # where lua_isnoneornil finds one.
  def test_a_nil_after_a_viewport_leaves_the_textures_size
    quad = Graphics::Quad.new(0, 0, 1, 1, 4, 4)

    quad.viewport = 1, 1, 2, 2, nil
    assert_equal [1.0, 1.0, 2.0, 2.0], quad.viewport
    assert_equal [4.0, 4.0], quad.texture_dimensions
    assert_raises(ArgumentError) { quad.viewport = 0, 0, 1, 1, 4 }
  end

  # luax_optbodyforshape (wrap_Physics.cpp:298-305) reads a nil as the Body,
  # which luax_checkbody then refuses.
  def test_a_nil_body_is_refused_as_no_body
    shapes = {
Lota::Physics::CircleShape => [1],
Lota::Physics::RectangleShape => [1, 1],
Lota::Physics::PolygonShape => [0, 0, 1, 0, 0, 1],
Lota::Physics::EdgeShape => [0, 0, 1, 1],
Lota::Physics::ChainShape => [false, 0, 0, 1, 0],
}

    shapes.each do |shape, arguments|
      error = assert_raises(TypeError) { shape.new(nil, *arguments) }
      assert_equal "wrong argument type NilClass (expected Lota::Physics::Body)", error.message
    end
  end

  # w_showFileDialog (wrap_Window.cpp:693) reads no settings where
  # lua_isnoneornil finds none, so the call gets as far as its type.
  def test_a_nil_where_a_file_dialogs_settings_go_is_no_settings
    error = assert_raises(ArgumentError) { Lota::Window.show_file_dialog(:forms, -> {}, nil) }

    assert_match(/\AInvalid file dialog type/, error.message)
  end

  # newVideo takes a nil for no settings (wrap_Graphics.lua, newVideo).
  def test_a_nil_where_a_videos_settings_go_is_no_settings
    video = Graphics::Video.new("resources/sample.ogv", nil)

    assert_equal Graphics::Video.new("resources/sample.ogv").dimensions, video.dimensions
    assert_raises(ArgumentError) { Graphics::Video.new("resources/sample.ogv", 1) }
  end

  # SoundData:setSample (wrap_SoundData.lua:99-105) takes a nil third
  # argument to mean that the second is the sample.
  def test_a_nil_after_a_sample_leaves_it_the_sample
    sound = Lota::Sound::SoundData.new(4, 44_100, 16, 1)

    sound.sample = 1, 0.5, nil

    assert_in_delta 0.5, sound.sample(1), 0.001
    assert_raises(TypeError) { sound.sample = 1, nil, 0.5 }
  end

  # w_updateMode (wrap_Window.cpp:153-177) raises given nothing, and takes a
  # nil for no settings.
  def test_updating_the_window_with_nil_changes_nothing
    output = in_a_window_of_its_own(<<~RUBY)
      size = Lota::Window.mode.first(2)
      p Lota::Window.update_mode(nil)
      p Lota::Window.mode.first(2) == size
      begin
        Lota::Window.update_mode
      rescue RuntimeError
        puts "RuntimeError"
      end
    RUBY

    assert_equal ["true", "true", "RuntimeError"], output
  end

  # w_setMode and w_updateMode (wrap_Window.cpp:130-177).
  def test_a_nil_where_the_windows_settings_go_is_no_settings
    output = in_a_window_of_its_own(<<~RUBY)
      p Lota::Window.set_mode(320, 240, nil)
      p Lota::Window.mode.first(2)
      p Lota::Window.update_mode(400, 300, nil)
      p Lota::Window.mode.first(2)
      begin
        Lota::Window.set_mode(320, 240, 1)
      rescue ArgumentError
        puts "ArgumentError"
      end
    RUBY

    assert_equal ["true", "[320, 240]", "true", "[400, 300]", "ArgumentError"], output
  end

  # What +script+ prints, run with the tests' window open in a Ruby of its
  # own (NativeHelper#ruby_of_its_own), since what it does to the window
  # would be there for the tests after it.
  private def in_a_window_of_its_own(script)
    native_test = File.dirname(loaded("lota_native_test"))
    helper = File.expand_path("../engine_helper", __dir__)
    opening = "require \"lota\"\nrequire \"lota_native_test\"\nrequire #{helper.dump}\nEngineHelper.open_window\n"
    output, status = ruby_of_its_own("-I#{native_test}", "-e", opening + script)

    assert_predicate status, :success?, output
    output.lines(chomp: true).grep_v("love.conf")
  end
end
