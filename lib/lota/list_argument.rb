# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The values a game passes to a method that takes any number of them, as
  # several arguments or as one Array, where LÖVE takes them as several
  # arguments or as one table (w_isDown in src/modules/keyboard/
  # wrap_Keyboard.cpp, and the functions like it). :nodoc:
  module ListArgument
    # The values in +arguments+: those of the Array that comes first, which
    # LÖVE reads alone, or the arguments themselves. An empty Array is no
    # values.
    #
    # Raises ArgumentError when there are no arguments, with LÖVE's message:
    # +method+ is Lota's name for the function (rule 23 of
    # doc/contributors/design/translation.md), and +expected+ is LÖVE's
    # words for what it takes.
    def self.read(arguments, method:, expected:)
      raise ArgumentError, "bad argument #1 to '#{method}' (#{expected})" if arguments.empty?

      values(arguments)
    end

    # The values in +arguments+, as read returns them, where LÖVE takes none
    # too. The method reads +before+ arguments ahead of them. Raises
    # ArgumentError for an argument after an Array, which LÖVE ignores.
    def self.values(arguments, before = 0)
      first = arguments.first
      return arguments unless first.is_a?(Array)

      ArgumentCount.check(before + arguments.size, before + 1)
      first
    end
  end
  private_constant :ListArgument
end
