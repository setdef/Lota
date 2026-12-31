# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "bindings_helper"

# The port refuses a wrap function that it can't write, naming what stops
# it, rather than write a binding that does something else. Each of these
# is one of LÖVE's, listed as no binding list lists it.
# test/tasks/bindings_port_test.rb has the shapes that LÖVE has none of.
class PortRefusalsTest < Minitest::Test
  include BindingsHelper

  def port(love_name, arguments: nil, assume: {})
    binding = Bindings::BindingList::Generated.new(love_name:, arguments:, assume:, reason: nil)
    entry = entry(love_name)
    Bindings::Port.new(entry, binding, native_name: "native", types: BindingsHelper.types,
      module_class: entry.function.wrap.instance_class, helpers: survey.catalog.helpers,
      guards: survey.catalog.guards, checks: survey.catalog.checks, optional_helpers: survey.catalog.optional_helpers)
  end

  # What Unsupported says of +love_name+, after its name.
  def refusal(love_name, **)
    error = assert_raises(Bindings::Port::Unsupported) { port(love_name, **).rbs }

    error.message.delete_prefix("#{love_name} ")
  end

  # LÖVE registers getPackedSize from a library, so no wrap file has its
  # body.
  def test_a_function_with_no_body_in_a_wrap_file
    assert_equal "is not readable", refusal("love.data.getPackedSize")
    assert_equal "is not readable", refusal("love.data.getPackedSize", assume: { "lua_isstring(L,1)" => true })
  end

  def test_a_release_of_what_is_not_pushed
    assert_equal "releases data, which it does not push", refusal("love.image.isCompressed")
  end

  def test_a_count_of_results_that_differs_by_path
    assert_equal "returns 0 or 1 values in the bound form", refusal("love.audio.getDistanceModel")
  end

  def test_an_argument_read_as_values_of_several_kinds
    assert_equal "reads argument 1 as object and string and integer", refusal("love.data.newByteData")
  end

  def test_an_argument_of_a_kind_the_port_has_no_parameter_for
    assert_equal "reads a variant argument", refusal("Channel:push")
  end

  def test_a_loop_that_fills_no_list
    assert_match(/\Ahas a loop in its bound form \(line \d+\)\z/, refusal("love.filesystem.getRequirePath"))
  end

  def test_a_return_of_another_wrap_functions_results
    assert_equal "returns w_newTexture(L)", refusal("love.graphics.newImage")
  end

  def test_a_count_of_arguments_past_those_bound
    assert_equal "counts its arguments past one it does not bind",
      refusal("love.graphics.setColorMask", arguments: 1)
  end

  def test_a_test_of_an_argument_that_is_not_bound
    assert_equal "tests argument 2, which it does not bind", refusal("love.graphics.newTextBatch")
  end

  def test_a_push_of_a_kind_the_port_has_no_result_for
    assert_equal "pushes with lua_pushcclosure", refusal("love.filesystem.lines")
  end

  def test_an_object_of_a_class_the_headers_do_not_give
    assert_equal "pushes CompressedImageData::type, whose class the headers do not give",
      refusal("love.image.newCompressedData")
  end

  def test_a_number_of_a_type_the_headers_do_not_give
    assert_equal "pushes 0, whose C++ type the headers do not give", refusal("File:lines")
  end

  # w_vibrate reads its seconds with luaL_optnumber(L, 1, 0.5)
  # (wrap_System.cpp), which a binding that takes none of them passes.
  def test_an_argument_past_those_bound_takes_loves_default
    port = port("love.system.vibrate", arguments: 0)

    assert_includes port.definition, "w_vibrate() {"
    assert_includes port.definition, "vibrate(0.5)"
  end
end
