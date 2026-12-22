# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/list_argument"

# How a method that takes several values, or one Array of them, reads its
# arguments, as LÖVE's isDown functions read theirs
# (vendor/love/src/modules/keyboard/wrap_Keyboard.cpp, w_isDown).
class ListArgumentTest < Minitest::Test
  def read(*arguments)
    Lota::ListArgument.read(arguments, method: "Lota::Keyboard.down?", expected: "string or table expected")
  end

  def test_several_arguments_are_the_values
    assert_equal %i[a b], read(:a, :b)
  end

  def test_an_array_is_the_values
    assert_equal %i[a b], read(%i[a b])
    assert_empty read([])
  end

  # istable asks only about the first argument, and the loop then reads
  # the table alone.
  def test_an_array_that_comes_first_is_read_alone
    assert_equal %i[a], read(%i[a], :b)
  end

  # luaL_argerror's words, with Lota's name for the method.
  def test_no_arguments_raise_loves_error
    error = assert_raises(ArgumentError) { read }

    assert_equal "bad argument #1 to 'Lota::Keyboard.down?' (string or table expected)", error.message
  end
end
