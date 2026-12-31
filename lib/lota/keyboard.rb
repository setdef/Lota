# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Keyboard
    def self.down?(*keys)
      Native::Keyboard.down?(names(keys, "Lota::Keyboard.down?"))
    end

    def self.scancode_down?(*scancodes)
      Native::Keyboard.scancode_down?(names(scancodes, "Lota::Keyboard.scancode_down?"))
    end

    def self.key_repeat=(enable)
      Native::Keyboard.set_key_repeat(enable)
    end

    def self.key_repeat?
      Native::Keyboard.key_repeat?
    end

    def self.text_input=(enable)
      if enable.is_a?(Array)
        flag, x, y, width, height = ArgumentCount.several(enable, 1..5)
        # The binding takes a nil for no area, and LÖVE counts the nil that
        # a game writes (rule 46).
        Lua.check_number(x) if enable.size > 1
        Native::Keyboard.set_text_input(flag, x, y, width, height)
      else
        Native::Keyboard.set_text_input(enable)
      end
    end

    def self.text_input?
      Native::Keyboard.text_input?
    end

    def self.screen_keyboard?
      Native::Keyboard.screen_keyboard?
    end

    def self.screen_keyboard_visible?
      Native::Keyboard.screen_keyboard_visible?
    end

    def self.scancode_from_key(key)
      Native::Keyboard.scancode_from_key(EnumName.of(key)).to_sym
    end

    def self.key_from_scancode(scancode)
      Native::Keyboard.key_from_scancode(EnumName.of(scancode)).to_sym
    end

    def self.modifier_active?(key)
      Native::Keyboard.modifier_active?(EnumName.of(key))
    end

    # The names of +keys+, which are LÖVE's list of arguments, or its one
    # table of them as an Array, for +method+, which an error names.
    private_class_method def self.names(keys, method)
      ListArgument.read(keys, method:, expected: "string or table expected").map { |key| EnumName.of(key) }
    end
  end
end
