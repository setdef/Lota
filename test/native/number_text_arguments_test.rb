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
  def setup
    EngineHelper.open_window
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

  def test_text_that_reads_as_no_number_raises_loves_error_with_the_methods_name
    {
      "Lota::Graphics.line_width=" => -> { Lota::Graphics.line_width = "wide" },
      "Lota::Graphics.circle" => -> { Lota::Graphics.circle(:fill, "left", 0, 5) },
      "Lota::Math::Transform#translate" => -> { Lota::Math::Transform.new.translate("", 0) },
    }.each do |method, call|
      error = assert_raises(TypeError, &call)

      assert_equal "bad argument to '#{method}' (number expected, got string)", error.message
    end
  end

  def test_a_name_takes_a_number_and_is_refused_as_a_name
    error = assert_raises(ArgumentError) { Lota::Graphics.circle(1, 0, 0, 5) }

    assert_match(/\AInvalid draw mode '1', expected one of: /, error.message)
  end

  # lua_type tells a glyph's text from its number, so text that reads as a
  # number is text here.
  def test_a_glyph_given_as_text_is_not_a_number
    font = Lota::Graphics.font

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
end
