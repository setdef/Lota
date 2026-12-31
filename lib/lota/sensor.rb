# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Sensor
    def self.sensor?(sensor_type)
      Native::Sensor.sensor?(EnumName.of(sensor_type))
    end

    def self.enabled?(sensor_type)
      Native::Sensor.enabled?(EnumName.of(sensor_type))
    end

    def self.enabled=(setting)
      sensor_type, enabled = ArgumentCount.several(setting, 2)
      Native::Sensor.set_enabled(EnumName.of(sensor_type), enabled)
    end

    def self.data(sensor_type)
      Native::Sensor.data(EnumName.of(sensor_type))
    end

    def self.name(*arguments)
      return super() if arguments.empty?

      sensor_type, = arguments
      raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 0..1)" if arguments.size > 1

      Native::Sensor.name(EnumName.of(sensor_type))
    end
  end
end
