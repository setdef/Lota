# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The ArgumentError a method raises for more arguments than it reads
  # (rule 44 of doc/contributors/design/translation.md), where Ruby can't
  # raise it: a writer takes everything after its = as one Array, and a
  # method that takes any number of arguments reads fewer in some of its
  # forms. :nodoc:
  module ArgumentCount
    # Raises ArgumentError when +given+, a count of arguments, is more than
    # +expected+, a count or a Range of them. Fewer than +expected+ is left
    # to the read of the missing argument, whose error names it.
    def self.check(given, expected)
      return if given <= (expected.is_a?(Range) ? expected.end : expected)

      raise ArgumentError, "wrong number of arguments (given #{given}, expected #{expected})"
    end

    # The arguments a writer was given as +value+, one alone or an Array of
    # several, of which it reads +expected+.
    def self.written(value, expected)
      return [value] unless value.is_a?(Array)

      check(value.size, expected)
      value
    end

    # +values+, which a writer that always takes several was given, once an
    # Array of them has no more than +expected+.
    def self.several(values, expected)
      check(size_of(values), expected)
      values
    end

    # How many arguments +values+ is: an Array's elements, or one.
    private_class_method def self.size_of(values)
      values.is_a?(Array) ? values.size : 1
    end

    # Raises ArgumentError unless the argument after the +count+ that a form
    # reads was left out, in a method whose other forms have a parameter for
    # it. A nil that the caller wrote there is an argument too, so
    # +left_out+ is what the parameter's default sets:
    # <tt>quad = (alone = true) && nil</tt>. Where a nil picks the form, as
    # one does in LÖVE wherever it asks lua_isnoneornil, more of them after it
    # are the same as nothing, and +left_out+ is whether each is nil.
    def self.none_after(count, left_out)
      refuse_after(count) unless left_out
    end

    # Raises what none_after raises, for a caller that has seen the argument
    # there. A call that a game makes every frame tests for one itself, and
    # so pays no method call for the count.
    def self.refuse_after(count)
      raise ArgumentError, "wrong number of arguments (given more than #{count}, expected #{count})"
    end
  end
  private_constant :ArgumentCount
end
