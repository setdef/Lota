# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    def self.meter
      Native::Physics.meter
    end

    def self.meter=(scale)
      Native::Physics.set_meter(scale)
    end

    def self.distance(shape1, shape2)
      Native::Physics.distance(shape1.__send__(:native), shape2.__send__(:native))
    end

    def self.compute_linear_stiffness(frequency, damping_ratio, body1, body2 = nil)
      Native::Physics.compute_linear_stiffness(frequency, damping_ratio, body1.__send__(:native), body2&.__send__(:native))
    end

    def self.compute_linear_frequency(stiffness, damping, body1, body2 = nil)
      Native::Physics.compute_linear_frequency(stiffness, damping, body1.__send__(:native), body2&.__send__(:native))
    end

    def self.compute_angular_stiffness(frequency, damping_ratio, body1, body2 = nil)
      Native::Physics.compute_angular_stiffness(frequency, damping_ratio, body1.__send__(:native), body2&.__send__(:native))
    end

    def self.compute_angular_frequency(stiffness, damping, body1, body2 = nil)
      Native::Physics.compute_angular_frequency(stiffness, damping, body1.__send__(:native), body2&.__send__(:native))
    end

    def self.new_circle_body(world, type, x, y, radius)
      body, shape = Native::Physics.new_circle_body(world.__send__(:native), EnumName.of(type), x, y, radius)
      [Body.__send__(:from_native, body), CircleShape.__send__(:from_native, shape)]
    end

    def self.new_rectangle_body(world, type, x, y, width, height, angle = 0)
      body, shape = Native::Physics.new_rectangle_body(world.__send__(:native), EnumName.of(type), x, y, width, height,
        angle)
      [Body.__send__(:from_native, body), PolygonShape.__send__(:from_native, shape)]
    end

    def self.new_polygon_body(world, type, *coordinates)
      body, shape = Native::Physics.new_polygon_body(world.__send__(:native), EnumName.of(type), ListArgument.values(coordinates, 2).flatten)
      [Body.__send__(:from_native, body), PolygonShape.__send__(:from_native, shape)]
    end

    def self.new_edge_body(world, type, x1, y1, x2, y2, prevx = nil, prevy = nil, nextx = nil, nexty = nil)
      ArgumentCount.none_after(6, [prevy, nextx, nexty].all?(&:nil?)) if prevx.nil?
      body, shape = Native::Physics.new_edge_body(world.__send__(:native), EnumName.of(type), x1, y1, x2, y2, prevx,
        prevy, nextx, nexty)
      [Body.__send__(:from_native, body), EdgeShape.__send__(:from_native, shape)]
    end

    def self.new_chain_body(world, type, loop, *coordinates)
      body, shape = Native::Physics.new_chain_body(world.__send__(:native), EnumName.of(type), loop, ListArgument.values(coordinates, 3).flatten)
      [Body.__send__(:from_native, body), ChainShape.__send__(:from_native, shape)]
    end

    # The Lota::Physics::Shape that wraps +native+, of its own class, or
    # +nil+.
    private_class_method def self.shape(native)
      case native
      when Native::CircleShape then CircleShape.__send__(:from_native, native)
      when Native::PolygonShape then PolygonShape.__send__(:from_native, native)
      when Native::EdgeShape then EdgeShape.__send__(:from_native, native)
      when Native::ChainShape then ChainShape.__send__(:from_native, native)
      when nil then nil
      else raise TypeError, "Lota has no class for the shape #{native.class}"
      end
    end

    # The Lota::Physics::Joint that wraps +native+, of its own
    # class.
    private_class_method def self.joint(native)
      case native
      when Native::DistanceJoint then DistanceJoint.__send__(:from_native, native)
      when Native::FrictionJoint then FrictionJoint.__send__(:from_native, native)
      when Native::GearJoint then GearJoint.__send__(:from_native, native)
      when Native::MotorJoint then MotorJoint.__send__(:from_native, native)
      when Native::MouseJoint then MouseJoint.__send__(:from_native, native)
      when Native::PrismaticJoint then PrismaticJoint.__send__(:from_native, native)
      when Native::PulleyJoint then PulleyJoint.__send__(:from_native, native)
      when Native::RevoluteJoint then RevoluteJoint.__send__(:from_native, native)
      when Native::RopeJoint then RopeJoint.__send__(:from_native, native)
      when Native::WeldJoint then WeldJoint.__send__(:from_native, native)
      when Native::WheelJoint then WheelJoint.__send__(:from_native, native)
      else raise TypeError, "Lota has no class for the joint #{native.class}"
      end
    end
  end
end

require_relative "physics/world"
require_relative "physics/body"
require_relative "physics/shape"
require_relative "physics/joint"
require_relative "physics/contact"
