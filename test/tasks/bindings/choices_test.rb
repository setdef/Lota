# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "bindings_helper"
require_relative "../../../tasks/bindings/choices"

# The choices of form read from LÖVE's own source.
class ChoicesTest < Minitest::Test
  include BindingsHelper

  def self.choices
    @choices ||= Bindings::Choices.of(BindingsHelper.survey, BindingsHelper::LOVE)
  end

  def assert_chooses(love_name, *expected)
    assert_empty expected - self.class.choices.fetch(love_name)
  end

  def test_a_choice_the_engines_own_cpp_makes_is_the_functions
    assert_chooses "Shape:setCategory", "lua_istable 1", "lua_gettop"
    assert_chooses "Shape:rayCast", "lua_isnoneornil 7"
    assert_chooses "World:setCallbacks", "lua_gettop", "lua_isnoneornil i"
    assert_chooses "World:setContactFilter", "lua_isnoneornil 1"
    assert_chooses "World:queryShapesInArea", "lua_gettop"
  end

  def test_a_function_the_engine_names_as_another_classs_is_not_a_functions
    refute_includes self.class.choices.fetch("World:rayCast"), "lua_isnoneornil 7"
  end

  def test_a_choice_loves_lua_makes_is_a_choice
    assert_chooses "ImageData:setPixel", "type r table", "nil a", "lua_istable 4"
    assert_chooses "SoundData:setSample", "nil sample"
    assert_chooses "love.graphics.newVideo", "nil settings", "field audio", "field dpiscale"
    assert_chooses "love.graphics.stencil", "nil action", "nil value", "nil keepvalues"
    assert_chooses "love.math.gammaToLinear", "type r table", "nil c"
  end

  def test_a_function_that_hands_its_call_on_chooses_as_the_one_it_calls
    assert_chooses "love.math.random", "nil l", "nil u"
  end

  def test_a_test_loves_lua_raises_by_is_no_choice
    refute_includes self.class.choices.fetch("ImageData:getPixel"), "type x number"
  end

  def test_a_test_of_an_argument_is_a_choice
    assert_chooses "love.graphics.draw", "luax_istype 2 Quad"
  end

  def test_a_test_of_whether_an_argument_is_given_is_a_choice
    assert_chooses "love.graphics.rectangle", "lua_isnoneornil 6", "lua_isnoneornil 8"
    assert_chooses "love.audio.stop", "lua_isnone 1"
    assert_chooses "love.graphics.setScissor", "lua_isnil 1"
  end

  def test_a_field_read_from_a_table_is_a_choice
    assert_chooses "love.font.newTrueTypeRasterizer", "field hinting", "field dpiscale", "field sdf"
    assert_chooses "love.graphics.setCanvas", "field depthstencil", "field mipmap", "field layer", "field face"
  end

  def test_a_field_the_engine_names_by_a_constant_has_its_name
    assert_chooses "love.window.setMode", "field fullscreentype", "field displayindex"
    assert_chooses "love.graphics.newCanvas", "field canvas", "field viewformats"
  end

  def test_a_field_read_by_a_key_pushed_to_the_stack_is_a_choice
    assert_chooses "love.audio.setEffect", "field type", "lua_type type", "lua_isnumber element"
    assert_chooses "Source:setFilter", "field type", "lua_type type"
  end

  def test_each_name_a_loop_reads_a_field_by_is_a_choice
    assert_chooses "love.graphics.newBuffer", "field vertex", "field shaderstorage", "field indirectarguments"
    assert_chooses "love.graphics.newShader", "field write"
  end

  def test_a_test_of_a_value_read_from_a_table_names_its_field
    assert_chooses "love.window.setMode", "lua_type depth", "lua_isnumber vsync", "lua_isboolean vsync"
    assert_chooses "love.graphics.newCanvas", "lua_type mipmaps"
  end

  def test_a_test_of_an_element_of_a_table_says_so
    assert_chooses "love.graphics.setCanvas", "lua_istable element"
    assert_chooses "love.graphics.points", "lua_istable element"
  end

  def test_a_read_that_takes_a_default_for_nil_is_a_choice
    assert_chooses "love.physics.newWorld", "luaL_optnumber 1", "luax_optboolean 3"
    assert_chooses "love.graphics.draw", "luaL_optnumber idx + 4"
    assert_chooses "love.graphics.newMesh", "luax_optnumberclamped01 element", "luaL_optinteger startindex"
    assert_chooses "love.graphics.setColor", "luaL_optnumber element", "luaL_optnumber 4"
    assert_chooses "love.window.setMode", "luaL_optinteger x", "luaL_optinteger y"
    assert_chooses "ImageData:setPixel", "luaL_optnumber element"
  end

  def test_a_choice_a_shared_function_of_the_wrap_files_makes_is_the_functions
    assert_chooses "love.graphics.draw", "luaL_optnumber idx + 4"
    assert_chooses "Mesh:setVertex", "luaL_optnumber startidx + i", "luax_optnumberclamped startidx + i"
    assert_chooses "love.sound.newDecoder", "luax_getfiledata idx"
  end

  def test_a_templates_choice_is_the_functions_that_calls_it
    assert_chooses "Data:getFloat", "luaL_optinteger 3"
    assert_chooses "ByteData:setFloat", "lua_type 3"
  end
end
