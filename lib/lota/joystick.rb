# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "joystick/joystick"

module Lota
  module Joystick
    def self.joysticks
      Native::Joystick.joysticks.map { |native| self::Joystick.__send__(:from_native, native) }
    end

    def self.joystick_count
      Native::Joystick.joystick_count
    end

    def self.background_events=(enable)
      Native::Joystick.set_background_events(enable)
    end

    def self.background_events?
      Native::Joystick.background_events?
    end

    def self.set_gamepad_mapping(guid, button, inputtype, inputindex, hatdir = nil)
      Native::Joystick.set_gamepad_mapping(guid, EnumName.of(button), EnumName.of(inputtype), inputindex,
        hatdir && EnumName.of(hatdir))
    end

    def self.load_gamepad_mappings(mappings)
      Native::Joystick.load_gamepad_mappings(mappings)
    end

    def self.save_gamepad_mappings(filename = nil)
      mappings = Native::Joystick.save_gamepad_mappings
      unless filename.nil?
        _, message = Filesystem.write(filename, mappings)
        raise message if message
      end
      mappings
    end

    def self.gamepad_mapping_string(guid)
      Native::Joystick.gamepad_mapping_string(guid)
    end
  end
end
