# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# A binding takes text where LÖVE's luaL_checknumber reads a number, and a
# number where its luaL_checkstring reads text (rule 43 of
# doc/contributors/design/translation.md). A binding's types decide it
# (ext/lota/native/arguments.hpp), so these check a few of each kind through
# Lota's own methods. What text reads as which number, and how a number is
# written, is in test/lua_test.rb.
class NumberTextArgumentsTest < Minitest::Test
  include NativeHelper

  def setup
    EngineHelper.open_window
  end

  # The pixels a small canvas has once the block has drawn to it, in the
  # drawing state LÖVE starts with, so a font or anything else that an
  # earlier test left set changes nothing.
  def drawn
    pixels = Lota::Graphics.push(:all) do
      Lota::Graphics.reset
      canvas = Lota::Graphics::Canvas.new(60, 40)
      Lota::Graphics.canvas = canvas
      Lota::Graphics.clear(0, 0, 0, 1)
      yield
      Lota::Graphics.canvas = nil
      Lota::Graphics.readback_texture(canvas).string
    end
    assert lit?(pixels), "nothing was drawn"
    pixels
  end

  def test_a_number_takes_text
    Lota::Graphics.line_width = "2.5"

    assert_in_delta 2.5, Lota::Graphics.line_width, 0
  ensure
    Lota::Graphics.line_width = 1
  end

  def test_a_whole_number_takes_text_and_cuts_it
    curve = Lota::Math::BezierCurve.new(0, 0, 10, 10, 20, 0)
    curve.remove_control_point(" 0x2.8 ")

    assert_equal [[0.0, 0.0], [20.0, 0.0]], [curve.control_point(1), curve.control_point(2)]
  end

  def test_an_optional_number_takes_text
    transform = Lota::Math::Transform.new
    transform.scale("2", "3")

    assert_equal [2.0, 3.0], transform.transform_point(1, 1)
  end

  def test_text_takes_a_number
    title = Lota::Window.title
    Lota::Window.title = 10.0

    assert_equal "10", Lota::Window.title
  ensure
    Lota::Window.title = title
  end

  def test_a_name_takes_a_number_and_is_refused_as_a_name
    error = assert_raises(ArgumentError) { Lota::Graphics.circle(1, 0, 0, 5) }

    assert_match(/\AInvalid draw mode '1', expected one of: /, error.message)
  end

  # The two lines a LÖVE tutorial is likeliest to have.
  def test_print_takes_a_number_to_print_and_text_for_a_position
    assert_equal drawn { Lota::Graphics.print("42", 10, 10) }, drawn { Lota::Graphics.print(42, 10, 10) }
    assert_equal drawn { Lota::Graphics.print("Score", 10, 10) }, drawn { Lota::Graphics.print("Score", "10", 10) }
    refute_equal drawn { Lota::Graphics.print("Score", 0, 10) }, drawn { Lota::Graphics.print("Score", "10", 10) }
  end

  # The font a test draws in may be one that lacks the test's glyphs, as
  # the image font of "ABCD" that Lövetest's test of Font ends with.
  def test_the_tests_of_text_pass_after_a_font_without_their_glyphs
    Lota::Graphics.push(:all) do
      Lota::Graphics.font = Lota::Graphics::ImageFont.new("resources/font-letters-cd.png", "CD")

      %w[
        test_print_takes_a_number_to_print_and_text_for_a_position
        test_a_glyph_given_as_text_is_not_a_number
      ].each { |name| assert_predicate NumberTextArgumentsTest.new(name).run, :passed?, name }
    end
  end

  def test_colored_text_takes_numbers_in_both_its_places
    font = Lota::Graphics::Font.new

    assert_equal Lota::Graphics::TextBatch.new(font, "0.1").dimensions,
      Lota::Graphics::TextBatch.new(font, [["1", 0, 0], 0.1]).dimensions
  end

  def test_a_list_of_numbers_takes_text
    assert_equal drawn { Lota::Graphics.polygon(:fill, 0, 0, 20, 0, 20, 20) },
      drawn { Lota::Graphics.polygon(:fill, "0", 0, "20", 0, "0x14", 20) }
  end

  def test_a_setting_takes_text
    canvas = Lota::Graphics::Canvas.new("16", 8, msaa: "0", dpiscale: "2")

    assert_equal [16, 8, 2.0], [canvas.width, canvas.height, canvas.dpi_scale]
  end

  # lua_type tells a glyph's text from its number, so text that reads as a
  # number is text here.
  def test_a_glyph_given_as_text_is_not_a_number
    font = Lota::Graphics::Font.new

    assert_equal font.width("A"), font.width(65)
    refute_equal font.width("A"), font.width("65")
  end

  # LÖVE's own Lua asks type() here, which doesn't convert.
  def test_a_function_love_writes_in_lua_takes_no_text_for_a_number
    image = Lota::Image::ImageData.new(1, 1)

    assert_raises(TypeError) { image.pixel("0", 0) }
    assert_raises(TypeError) { Lota::Math.random("6") }
    assert_raises(TypeError) { Lota::Math.perlin_noise("0.5") }
    assert_raises(TypeError) { Lota::Math::RandomGenerator.new.random_normal("1") }
  end

  def test_text_that_reads_as_no_number_raises_loves_error_with_the_methods_name
    {
      "Lota::Graphics.line_width=" => -> { Lota::Graphics.line_width = "wide" },
      "Lota::Graphics.print" => -> { Lota::Graphics.print("Score", "left", 10) },
      "Lota::Graphics::Canvas.new" => -> { Lota::Graphics::Canvas.new("wide", 4) },
      "Lota::Graphics::Font.new" => -> { Lota::Graphics::Font.new(12, :mono, "two") },
      "Lota::Graphics.circle" => -> { Lota::Graphics.circle(:fill, "left", 0, 5) },
      "Lota::Math::Transform#translate" => -> { Lota::Math::Transform.new.translate("", 0) },
    }.each do |method, call|
      error = assert_raises(TypeError, &call)

      assert_equal "bad argument to '#{method}' (number expected, got string)", error.message
    end
  end
end
