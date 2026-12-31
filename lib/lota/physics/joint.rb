# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    class Joint < Object
      # The Joint that wraps +native+, one for each engine Joint while it
      # lives.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        joint = allocate
        joint.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, joint)
        joint
      end

      def get_type
        native.get_type.to_sym
      end

      def bodies
        first, second = native.bodies
        [Body.__send__(:from_native, first), Body.__send__(:from_native, second)]
      end

      def anchors
        native.anchors
      end

      def reaction_force(dt)
        native.reaction_force(dt)
      end

      def reaction_torque(dt)
        native.reaction_torque(dt)
      end

      def collide_connected
        native.collide_connected
      end

      def user_data
        native.user_data
      end

      def user_data=(value)
        native.set_user_data(value)
      end

      def destroyed?
        native.destroyed?
      end

      def destroy
        native.destroy
      end

      # LÖVE's luax_optboolean (src/common/runtime.cpp:270-275): +value+
      # when it is true or false, and +default+ for anything else.
      private_class_method def self.flag(value, default)
        case value
        when true then true
        when false then false
        else default
        end
      end
    end

    class DistanceJoint < Joint
      def self.new(body1, body2, x1, y1, x2, y2, collide_connected = nil)
        from_native(Native::Physics.new_distance_joint(body1.__send__(:native), body2.__send__(:native), x1, y1, x2, y2,
          flag(collide_connected, false)))
      end

      def length
        @native.length
      end

      def length=(length)
        @native.set_length(length)
      end

      def stiffness
        @native.stiffness
      end

      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      def damping
        @native.damping
      end

      def damping=(damping)
        @native.set_damping(damping)
      end
    end

    class MouseJoint < Joint
      def self.new(body, x, y)
        from_native(Native::Physics.new_mouse_joint(body.__send__(:native), x, y))
      end

      def bodies
        body, = @native.bodies
        [Body.__send__(:from_native, body), nil]
      end

      def target
        @native.target
      end

      def target=(target)
        x, y = ArgumentCount.several(target, 2)
        @native.set_target(x, y)
      end

      def max_force
        @native.max_force
      end

      def max_force=(force)
        @native.set_max_force(force)
      end

      def stiffness
        @native.stiffness
      end

      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      def damping
        @native.damping
      end

      def damping=(damping)
        @native.set_damping(damping)
      end
    end

    class RevoluteJoint < Joint
      def self.new(body1, body2, *arguments)
        anchors, collide, angle = Joint.__send__(:anchored, arguments, 2, reference: true)
        x_a, y_a, x_b, y_b = anchors
        from_native(Native::Physics.new_revolute_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b,
          flag(collide, false), angle))
      end

      def joint_angle
        @native.joint_angle
      end

      def joint_speed
        @native.joint_speed
      end

      def motor_enabled?
        @native.motor_enabled?
      end

      def motor_enabled=(enabled)
        @native.set_motor_enabled(enabled)
      end

      def motor_speed
        @native.motor_speed
      end

      def motor_speed=(speed)
        @native.set_motor_speed(speed)
      end

      def max_motor_torque
        @native.max_motor_torque
      end

      def max_motor_torque=(torque)
        @native.set_max_motor_torque(torque)
      end

      def motor_torque(inv_dt)
        @native.motor_torque(inv_dt)
      end

      def limits_enabled?
        @native.limits_enabled?
      end

      def limits_enabled=(enabled)
        @native.set_limits_enabled(enabled)
      end

      def lower_limit
        @native.lower_limit
      end

      def lower_limit=(limit)
        @native.set_lower_limit(limit)
      end

      def upper_limit
        @native.upper_limit
      end

      def upper_limit=(limit)
        @native.set_upper_limit(limit)
      end

      def limits
        @native.limits
      end

      def limits=(limits)
        lower, upper = ArgumentCount.several(limits, 2)
        @native.set_limits(lower, upper)
      end

      def reference_angle
        @native.reference_angle
      end
    end

    class FrictionJoint < Joint
      def self.new(body1, body2, *arguments)
        anchors, collide = Joint.__send__(:anchored, arguments, 2)
        x_a, y_a, x_b, y_b = anchors
        from_native(Native::Physics.new_friction_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b,
          flag(collide, false)))
      end

      def max_force
        @native.max_force
      end

      def max_force=(force)
        @native.set_max_force(force)
      end

      def max_torque
        @native.max_torque
      end

      def max_torque=(torque)
        @native.set_max_torque(torque)
      end
    end

    class WeldJoint < Joint
      def self.new(body1, body2, *arguments)
        anchors, collide, angle = Joint.__send__(:anchored, arguments, 2, reference: true)
        x_a, y_a, x_b, y_b = anchors
        from_native(Native::Physics.new_weld_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b,
          flag(collide, false), angle))
      end

      def stiffness
        @native.stiffness
      end

      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      def damping
        @native.damping
      end

      def damping=(damping)
        @native.set_damping(damping)
      end

      def reference_angle
        @native.reference_angle
      end
    end

    class PrismaticJoint < Joint
      def self.new(body1, body2, *arguments)
        anchors, collide, angle = Joint.__send__(:anchored, arguments, 4, reference: true)
        x_a, y_a, x_b, y_b, ax, ay = anchors
        from_native(Native::Physics.new_prismatic_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b, ax, ay,
          flag(collide, false), angle))
      end

      def joint_translation
        @native.joint_translation
      end

      def joint_speed
        @native.joint_speed
      end

      def motor_enabled?
        @native.motor_enabled?
      end

      def motor_enabled=(enabled)
        @native.set_motor_enabled(enabled)
      end

      def motor_speed
        @native.motor_speed
      end

      def motor_speed=(speed)
        @native.set_motor_speed(speed)
      end

      def max_motor_force
        @native.max_motor_force
      end

      def max_motor_force=(force)
        @native.set_max_motor_force(force)
      end

      def motor_force(inv_dt)
        @native.motor_force(inv_dt)
      end

      def limits_enabled?
        @native.limits_enabled?
      end

      def limits_enabled=(enabled)
        @native.set_limits_enabled(enabled)
      end

      def lower_limit
        @native.lower_limit
      end

      def lower_limit=(limit)
        @native.set_lower_limit(limit)
      end

      def upper_limit
        @native.upper_limit
      end

      def upper_limit=(limit)
        @native.set_upper_limit(limit)
      end

      def limits
        @native.limits
      end

      def limits=(limits)
        lower, upper = ArgumentCount.several(limits, 2)
        @native.set_limits(lower, upper)
      end

      def axis
        @native.axis
      end

      def reference_angle
        @native.reference_angle
      end
    end

    class WheelJoint < Joint
      def self.new(body1, body2, *arguments)
        anchors, collide = Joint.__send__(:anchored, arguments, 4)
        x_a, y_a, x_b, y_b, ax, ay = anchors
        from_native(Native::Physics.new_wheel_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b, ax, ay,
          flag(collide, false)))
      end

      def joint_translation
        @native.joint_translation
      end

      def joint_speed
        @native.joint_speed
      end

      def motor_enabled?
        @native.motor_enabled?
      end

      def motor_enabled=(enabled)
        @native.set_motor_enabled(enabled)
      end

      def motor_speed
        @native.motor_speed
      end

      def motor_speed=(speed)
        @native.set_motor_speed(speed)
      end

      def max_motor_torque
        @native.max_motor_torque
      end

      def max_motor_torque=(torque)
        @native.set_max_motor_torque(torque)
      end

      def motor_torque(inv_dt)
        @native.motor_torque(inv_dt)
      end

      def spring_stiffness
        @native.spring_stiffness
      end

      def spring_stiffness=(stiffness)
        @native.set_spring_stiffness(stiffness)
      end

      def spring_damping
        @native.spring_damping
      end

      def spring_damping=(damping)
        @native.set_spring_damping(damping)
      end

      def stiffness
        @native.stiffness
      end

      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      def damping
        @native.damping
      end

      def damping=(damping)
        @native.set_damping(damping)
      end

      def axis
        @native.axis
      end
    end

    class PulleyJoint < Joint
      def self.new(body1, body2, gx1, gy1, gx2, gy2, x1, y1, x2, y2, ratio = 1, collide_connected = nil)
        from_native(Native::Physics.new_pulley_joint(body1.__send__(:native), body2.__send__(:native), gx1, gy1, gx2, gy2, x1, y1, x2, y2,
          ratio, flag(collide_connected, true)))
      end

      def ground_anchors
        @native.ground_anchors
      end

      def length_a
        @native.length_a
      end

      def length_b
        @native.length_b
      end

      def ratio
        @native.ratio
      end
    end

    class GearJoint < Joint
      def self.new(joint1, joint2, ratio = 1, collide_connected = nil)
        from_native(Native::Physics.new_gear_joint(joint1.__send__(:native), joint2.__send__(:native), ratio,
          flag(collide_connected, false)))
      end

      def ratio
        @native.ratio
      end

      def ratio=(ratio)
        @native.set_ratio(ratio)
      end

      def joints
        first, second = @native.joints
        [Physics.__send__(:joint, first), Physics.__send__(:joint, second)]
      end
    end

    class RopeJoint < Joint
      def self.new(body1, body2, x1, y1, x2, y2, max_length, collide_connected = nil)
        from_native(Native::Physics.new_rope_joint(body1.__send__(:native), body2.__send__(:native), x1, y1, x2, y2, max_length,
          flag(collide_connected, false)))
      end

      def max_length
        @native.max_length
      end

      def max_length=(length)
        @native.set_max_length(length)
      end
    end

    class MotorJoint < Joint
      def self.new(body1, body2, correction_factor = nil, collide_connected = nil)
        ArgumentCount.none_after(2, collide_connected.nil?) if correction_factor.nil?
        from_native(Native::Physics.new_motor_joint(body1.__send__(:native), body2.__send__(:native), correction_factor,
          flag(collide_connected, false)))
      end

      def linear_offset
        @native.linear_offset
      end

      def linear_offset=(offset)
        x, y = ArgumentCount.several(offset, 2)
        @native.set_linear_offset(x, y)
      end

      def angular_offset
        @native.angular_offset
      end

      def angular_offset=(offset)
        @native.set_angular_offset(offset)
      end

      def max_force
        @native.max_force
      end

      def max_force=(force)
        @native.set_max_force(force)
      end

      def max_torque
        @native.max_torque
      end

      def max_torque=(torque)
        @native.set_max_torque(torque)
      end

      def correction_factor
        @native.correction_factor
      end

      def correction_factor=(factor)
        @native.set_correction_factor(factor)
      end
    end

    class Joint
      # LÖVE's choice of a joint factory's form by lua_gettop: the anchors,
      # as +short+ numbers, where the first anchor is the second one too, or
      # two more when given, then whether the Bodies collide, and a
      # reference angle, which comes only after both
      # anchors, and which LÖVE reads with luaL_checknumber wherever
      # lua_gettop reaches it, so an explicit nil there is refused; a
      # factory with no reference angle reads nothing there.
      private_class_method def self.anchored(arguments, short, reference: false)
        long = short + 2
        ArgumentCount.check(arguments.size + 2, (short + 2)..(long + (reference ? 4 : 3)))
        count = (arguments.size >= long) ? long : short
        angle = (reference && count == long && arguments.size > count + 1) ? number(arguments[count + 1]) : nil
        anchors = arguments.first(count).map { |value| number(value) }
        [(count == long) ? anchors : anchors.first(2) + anchors, arguments[count], angle]
      end

      # A number a joint factory reads with luaL_checknumber.
      private_class_method def self.number(value)
        Lua.check_number(value)
      end
    end
  end
end
