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
    # LÖVE reads alone, or the arguments themselves.
    def self.read(arguments)
      first = arguments.first
      first.is_a?(Array) ? first : arguments
    end
  end
end
