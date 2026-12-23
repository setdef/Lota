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
