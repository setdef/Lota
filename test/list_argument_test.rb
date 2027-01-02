# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/argument_count"
require "lota/list_argument"

module Lota
  # How a method that takes several values, or one Array of them, reads its
  # arguments, as LÖVE's isDown functions read theirs
  # (vendor/love/src/modules/keyboard/wrap_Keyboard.cpp, w_isDown).
  class ListArgumentTest < Minitest::Test
    def read(*arguments)
      ListArgument.read(arguments, method: "Lota::Keyboard.down?", expected: "string or table expected")
    end

    def test_several_arguments_are_the_values
      assert_equal %i[a b], read(:a, :b)
    end

    def test_an_array_is_the_values
      assert_equal %i[a b], read(%i[a b])
      assert_empty read([])
    end

    # istable asks only about the first argument, and the loop then reads
    # the table alone, so LÖVE ignores what comes after it, and Lota refuses
    # it (rule 44 of doc/contributors/design/translation.md).
    def test_an_argument_after_an_array_is_refused
      error = assert_raises(ArgumentError) { read(%i[a], :b) }

      assert_equal "wrong number of arguments (given 2, expected 1)", error.message
    end

    # The arguments a method reads ahead of its values count too.
    def test_values_may_come_after_other_arguments_and_be_none
      assert_equal [1, 2], ListArgument.values([[1, 2]], 2)
      assert_empty ListArgument.values([])
      error = assert_raises(ArgumentError) { ListArgument.values([[1, 2], 3], 2) }

      assert_equal "wrong number of arguments (given 4, expected 3)", error.message
    end

    # luaL_argerror's words, with Lota's name for the method.
    def test_no_arguments_raise_loves_error
      error = assert_raises(ArgumentError) { read }

      assert_equal "bad argument #1 to 'Lota::Keyboard.down?' (string or table expected)", error.message
    end
  end
end
