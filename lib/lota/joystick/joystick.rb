# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Joystick
    class Joystick < Object
      # The Joystick that wraps +native+, the same one each time while it
      # lives, as LÖVE gives Lua the same userdata for the same joystick.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        joystick = allocate
        joystick.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, joystick)
        joystick
      end

      def connected?
        @native.connected?
      end

      def name
        @native.name
      end

      def id
        @native.id #: [Integer, Integer?]
      end

      def guid
        @native.guid
      end

      def device_info
        @native.device_info
      end

      def device_power_info
        state, percent = @native.device_power_info
        [state.to_s.to_sym, percent.is_a?(Integer) ? percent : nil]
      end

      def device_connection_state
        @native.device_connection_state.to_sym
      end

      def joystick_type
        @native.joystick_type.to_sym
      end

      def axis_count
        @native.axis_count
      end

      def button_count
        @native.button_count
      end

      def hat_count
        @native.hat_count
      end

      def axis(axis)
        @native.axis(axis)
      end

      def axes
        @native.axes
      end

      def hat(hat)
        @native.hat(hat).to_sym
      end

      def down?(*buttons)
        list = ListArgument.read(buttons, method: "Lota::Joystick::Joystick#down?", expected: "number or table expected") #: Array[number_or_text]
        @native.down?(list)
      end

      def player_index=(index)
        @native.set_player_index(index)
      end

      def player_index
        @native.player_index
      end

      def gamepad?
        @native.gamepad?
      end

      def gamepad_type
        @native.gamepad_type.to_sym
      end

      def gamepad_axis(axis)
        @native.gamepad_axis(EnumName.of(axis))
      end

      def gamepad_down?(*buttons)
        names = ListArgument.read(buttons, method: "Lota::Joystick::Joystick#gamepad_down?", expected: "string or table expected")
        @native.gamepad_down?(names.map { |button| EnumName.of(button) })
      end

      def gamepad_mapping(button)
        type, index, hat = @native.gamepad_mapping(EnumName.of(button))
        return [] unless type.is_a?(String) && index.is_a?(Integer)

        hat.is_a?(String) ? [type.to_sym, index, hat.to_sym] : [type.to_sym, index]
      end

      def gamepad_mapping_string
        @native.gamepad_mapping_string
      end

      def vibration_supported?
        @native.vibration_supported?
      end

      def set_vibration(left = nil, right = nil, duration = nil)
        if left.nil?
          ArgumentCount.none_after(1, right.nil? && duration.nil?)
          return @native.set_vibration
        end

        @native.set_vibration(left, right, duration || -1.0)
      end

      def vibration
        @native.vibration
      end

      def sensor?(sensor_type)
        @native.sensor?(EnumName.of(sensor_type))
      end

      def sensor_enabled?(sensor_type)
        @native.sensor_enabled?(EnumName.of(sensor_type))
      end

      def sensor_enabled=(setting)
        sensor_type, enabled = ArgumentCount.several(setting, 2)
        @native.set_sensor_enabled(EnumName.of(sensor_type), enabled)
      end

      def sensor_data(sensor_type)
        @native.sensor_data(EnumName.of(sensor_type))
      end

      def connected_index
        @native.connected_index
      end
    end
  end
end
