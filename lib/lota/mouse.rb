# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "mouse/cursor"

module Lota
  module Mouse
    def self.system_cursor(ctype)
      Cursor.__send__(:from_native, Native::Mouse.system_cursor(ctype.to_s))
    end

    def self.cursor=(cursor)
      if cursor.nil?
        Native::Mouse.set_cursor
      else
        raise TypeError, "wrong argument type #{cursor.class} (expected Lota::Mouse::Cursor)" unless cursor.is_a?(Cursor)

        Native::Mouse.set_cursor(cursor.__send__(:native))
      end
    end

    def self.cursor
      native = Native::Mouse.cursor
      native && Cursor.__send__(:from_native, native)
    end

    def self.x
      Native::Mouse.x
    end

    def self.y
      Native::Mouse.y
    end

    def self.position
      Native::Mouse.position
    end

    def self.global_position
      Native::Mouse.global_position
    end

    def self.x=(x)
      Native::Mouse.set_x(x)
    end

    def self.y=(y)
      Native::Mouse.set_y(y)
    end

    def self.position=(position)
      x, y = ArgumentCount.several(position, 2)
      Native::Mouse.set_position(x, y)
    end

    def self.down?(*buttons)
      list = ListArgument.read(buttons, method: "Lota::Mouse.down?", expected: "number or table expected") #: Array[number_or_text]
      Native::Mouse.down?(list)
    end

    def self.visible=(visible)
      Native::Mouse.set_visible(visible)
    end

    def self.visible?
      Native::Mouse.visible?
    end

    def self.grabbed=(grabbed)
      Native::Mouse.set_grabbed(grabbed)
    end

    def self.grabbed?
      Native::Mouse.grabbed?
    end

    def self.set_relative_mode(relative)
      Native::Mouse.set_relative_mode(relative)
    end

    def self.relative_mode
      Native::Mouse.relative_mode
    end

    def self.cursor_supported?
      Native::Mouse.cursor_supported?
    end
  end
end
