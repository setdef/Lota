# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "../lib/lota/argument_count"

# The ArgumentError for more arguments than a method reads, in Ruby's own
# words, where Ruby can't raise it.
class ArgumentCountTest < Minitest::Test
  def refusal(&) = assert_raises(ArgumentError, &).message

  def test_more_than_the_most_expected_raises
    assert_equal "wrong number of arguments (given 3, expected 2)", refusal { Lota::ArgumentCount.check(3, 2) }
    assert_equal "wrong number of arguments (given 5, expected 2..4)", refusal { Lota::ArgumentCount.check(5, 2..4) }
  end

  def test_too_few_are_left_to_the_read_of_the_missing_one
    assert_nil Lota::ArgumentCount.check(2, 2)
    assert_nil Lota::ArgumentCount.check(0, 2..4)
  end

  def test_a_writers_arguments_are_its_array_or_its_one_value
    assert_equal [1, 2], Lota::ArgumentCount.written([1, 2], 2)
    assert_equal [1], Lota::ArgumentCount.written(1, 2)
    assert_equal [nil], Lota::ArgumentCount.written(nil, 2)
    assert_equal "wrong number of arguments (given 3, expected 1..2)", refusal { Lota::ArgumentCount.written([1, 2, 3], 1..2) }
  end

  def test_several_are_given_back_as_they_came
    values = [1, 2]

    assert_same values, Lota::ArgumentCount.several(values, 2)
    assert_equal 1, Lota::ArgumentCount.several(1, 2)
    assert_equal "wrong number of arguments (given 2, expected 1)", refusal { Lota::ArgumentCount.several(values, 1) }
  end

  def test_anything_after_a_forms_last_argument_raises
    assert_nil Lota::ArgumentCount.none_after(2, true)
    assert_equal "wrong number of arguments (given more than 2, expected 2)", refusal { Lota::ArgumentCount.none_after(2, nil) }
  end
end
