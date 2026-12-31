# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Settings
    # The settings LÖVE does not know, which each part of Settings accepts
    # and keeps, as a Lua table keeps any key it is given, and which no
    # part of Lota reads.
    module UnknownSettings
      # The name of a writer a setting could have: a Lua identifier, as
      # <tt>t.name = value</tt> spells it, followed by =.
      WRITER = /\A[A-Za-z_]\w*=\z/

      # The name of a setting's reader: a Lua identifier, as
      # <tt>t.name</tt> spells it.
      READER = /\A[A-Za-z_]\w*\z/

      # Keeps +value+ for <tt>name=</tt>, or returns what was kept for
      # +name+, or +nil+ for a setting never set, as Lua returns nil for a
      # missing key (doc/contributors/design/game.md). Anything else, such as a
      # reader given arguments, raises NoMethodError.
      private def method_missing(name, *arguments)
        if WRITER.match?(name) && arguments.size == 1
          kept = @unknown_settings ||= {} #: Hash[Symbol, top]
          kept[name.name.chomp("=").to_sym] = arguments.first
        elsif arguments.empty? && READER.match?(name)
          @unknown_settings&.[](name)
        else
          super
        end
      end

      # Whether +name+ is a setting's writer, or the reader of a setting
      # already kept. A setting never set reads as +nil+ but is not one
      # the object responds to, so that Ruby's implicit conversions, which
      # ask respond_to? first, find no +to_ary+ or +to_str+ here.
      private def respond_to_missing?(name, include_private = false)
        WRITER.match?(name) || @unknown_settings&.key?(name.to_sym) || super
      end
    end
    private_constant :UnknownSettings
  end
end
