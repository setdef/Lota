# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Touch
    def self.touches(filter = nil)
      Native::Touch.touches(filter && EnumName.of(filter))
    end

    def self.position(id)
      Native::Touch.position(touch_id(id))
    end

    def self.pressure(id)
      Native::Touch.pressure(touch_id(id))
    end

    def self.device_type(id)
      Native::Touch.device_type(touch_id(id)).to_sym
    end

    def self.mouse?(id)
      Native::Touch.mouse?(touch_id(id))
    end

    # +id+, or TypeError unless it is an Integer, as LÖVE's
    # luax_checktouchid raises for anything but the light userdata it
    # pushes (wrap_Touch.cpp:36-42), which Lota gives Ruby as an Integer.
    private_class_method def self.touch_id(id)
      case id
      when Integer then id
      else raise TypeError, "wrong argument type #{id.class} (expected Integer)"
      end
    end
  end
end
