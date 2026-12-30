# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    # A constraint between two Bodies, matching LÖVE's Joint
    # (src/modules/physics/box2d/Joint.h).
    #
    # Each Joint is of one of its subclasses, made by that class's +new+.
    # Each method raises RuntimeError ("Attempt to use destroyed joint.")
    # once the Joint is destroyed, but #destroyed? and #destroy. LÖVE's
    # Joint:getType is #get_type, and a Joint has no +type+ (rules 34 and 41 of
    # doc/contributors/design/translation.md).
    #
    # === Example
    #
    #   joint = Lota::Physics::DistanceJoint.new(a, b, 10, 10, 20, 20)
    #   joint.anchors # => [10.0, 10.0, 20.0, 20.0]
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

      # Which kind of Joint this is, as a Symbol, matching Joint:getType:
      # <tt>:distance</tt>, <tt>:revolute</tt>, and so on (rules 9 and 34 of
      # doc/contributors/design/translation.md).
      #
      # === Example
      #
      #   joint.get_type # => :distance
      def get_type
        @native.get_type.to_sym
      end

      # The two Bodies the Joint joins, as an Array, matching
      # Joint:getBodies.
      #
      # === Example
      #
      #   a, b = joint.bodies
      def bodies
        @native.bodies.map { |body| Body.__send__(:from_native, body) }
      end

      # Where the Joint holds each Body, in the World's coordinates, as an
      # Array of the first anchor's x and y and the second's, matching
      # Joint:getAnchors.
      #
      # === Example
      #
      #   x1, y1, x2, y2 = joint.anchors
      def anchors
        @native.anchors
      end

      # The force on the second Body at its anchor for a step of +dt+
      # seconds, as an Array of its x and y, matching Joint:getReactionForce.
      #
      # === Example
      #
      #   fx, fy = joint.reaction_force(1 / 60.0)
      def reaction_force(dt)
        @native.reaction_force(dt)
      end

      # The torque on the second Body for a step of +dt+ seconds, as a
      # Float, matching Joint:getReactionTorque.
      #
      # === Example
      #
      #   joint.reaction_torque(1 / 60.0) # => 0.0
      def reaction_torque(dt)
        @native.reaction_torque(dt)
      end

      # Whether the two Bodies collide with each other, matching
      # Joint:getCollideConnected.
      #
      # === Example
      #
      #   joint.collide_connected # => true
      def collide_connected
        @native.collide_connected
      end

      # The value the game attached to the Joint, or +nil+, matching
      # Joint:getUserData.
      #
      # === Example
      #
      #   joint.user_data # => "hello"
      def user_data
        @native.user_data
      end

      # Attaches any value to the Joint, matching Joint:setUserData.
      #
      # === Example
      #
      #   joint.user_data = "hello"
      def user_data=(value)
        @native.set_user_data(value)
      end

      # Whether the Joint was destroyed, matching Joint:isDestroyed.
      #
      # === Example
      #
      #   joint.destroyed? # => false
      def destroyed?
        @native.destroyed?
      end

      # Destroys the Joint, matching Joint:destroy.
      #
      # === Example
      #
      #   joint.destroy
      def destroy
        @native.destroy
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

    # Keeps two Bodies a distance apart, matching LÖVE's DistanceJoint.
    class DistanceJoint < Joint
      # Joins +body1+ at +x1+, +y1+ to +body2+ at +x2+, +y2+, matching
      # love.physics.newDistanceJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newDistanceJoint).
      #
      # === Example
      #
      #   Lota::Physics::DistanceJoint.new(a, b, 10, 10, 20, 20, true)
      def self.new(body1, body2, x1, y1, x2, y2, collide_connected = nil)
        from_native(Native::Physics.new_distance_joint(body1.__send__(:native), body2.__send__(:native), x1, y1, x2, y2,
          flag(collide_connected, false)))
      end

      # The distance the joint keeps between its anchors, in pixels, as a
      # Float, matching DistanceJoint:getLength.
      #
      # === Example
      #
      #   joint.length # => 14.142
      def length
        @native.length
      end

      # Sets the distance the joint keeps between its anchors, matching
      # DistanceJoint:setLength.
      #
      # === Example
      #
      #   joint.length = 50
      def length=(length)
        @native.set_length(length)
      end

      # The joint's spring stiffness, as a Float, matching
      # DistanceJoint:getStiffness.
      #
      # === Example
      #
      #   joint.stiffness # => 0.0
      def stiffness
        @native.stiffness
      end

      # Sets the joint's spring stiffness, matching
      # DistanceJoint:setStiffness.
      #
      # === Example
      #
      #   joint.stiffness = 10
      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      # The joint's spring damping, as a Float, matching
      # DistanceJoint:getDamping.
      #
      # === Example
      #
      #   joint.damping # => 0.0
      def damping
        @native.damping
      end

      # Sets the joint's spring damping, matching DistanceJoint:setDamping.
      #
      # === Example
      #
      #   joint.damping = 0.5
      def damping=(damping)
        @native.set_damping(damping)
      end
    end

    # Drags a Body toward a target, matching LÖVE's MouseJoint.
    class MouseJoint < Joint
      # Holds +body+ at the world point +x+, +y+, matching
      # love.physics.newMouseJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newMouseJoint).
      #
      # === Example
      #
      #   Lota::Physics::MouseJoint.new(body, 10, 10)
      def self.new(body, x, y)
        from_native(Native::Physics.new_mouse_joint(body.__send__(:native), x, y))
      end

      # The world point the joint pulls its Body toward, as an Array of its
      # x and y Floats, matching MouseJoint:getTarget.
      #
      # === Example
      #
      #   x, y = joint.target
      def target
        @native.target
      end

      # Moves the point the joint pulls its Body toward, matching
      # MouseJoint:setTarget, whose two values rule 6 of
      # doc/contributors/design/translation.md makes one Array.
      #
      # === Example
      #
      #   joint.target = Lota::Mouse.position
      def target=(target)
        x, y = ArgumentCount.several(target, 2)
        @native.set_target(x, y)
      end

      # The most force the joint pulls with, as a Float, matching
      # MouseJoint:getMaxForce.
      #
      # === Example
      #
      #   joint.max_force # => 3000.0
      def max_force
        @native.max_force
      end

      # Sets the most force the joint pulls with, matching
      # MouseJoint:setMaxForce.
      #
      # === Example
      #
      #   joint.max_force = 5000
      def max_force=(force)
        @native.set_max_force(force)
      end

      # The joint's spring stiffness, as a Float, matching
      # MouseJoint:getStiffness.
      #
      # === Example
      #
      #   joint.stiffness # => 4.5
      def stiffness
        @native.stiffness
      end

      # Sets the joint's spring stiffness, matching MouseJoint:setStiffness.
      # Raises RuntimeError ("MouseJoint Stiffness must be a positive
      # number.") for a stiffness that is not positive, as LÖVE does.
      #
      # === Example
      #
      #   joint.stiffness = 10
      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      # The joint's spring damping, as a Float, matching
      # MouseJoint:getDamping.
      #
      # === Example
      #
      #   joint.damping # => 0.7
      def damping
        @native.damping
      end

      # Sets the joint's spring damping, matching MouseJoint:setDamping.
      #
      # === Example
      #
      #   joint.damping = 0.5
      def damping=(damping)
        @native.set_damping(damping)
      end
    end

    # Lets two Bodies turn about a shared point, matching LÖVE's
    # RevoluteJoint.
    class RevoluteJoint < Joint
      # Joins +body1+ and +body2+ at a point, matching
      # love.physics.newRevoluteJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newRevoluteJoint), with LÖVE's forms chosen by
      # how many +arguments+ there are: <tt>x, y, collide_connected =
      # false</tt>, both anchors at one point, or <tt>x1, y1, x2, y2,
      # collide_connected = false, reference_angle</tt>.
      #
      # === Example
      #
      #   Lota::Physics::RevoluteJoint.new(a, b, 10, 10, true)
      def self.new(body1, body2, *arguments)
        anchors, collide, angle = Joint.__send__(:anchored, arguments, 2, reference: true)
        x_a, y_a, x_b, y_b = anchors
        from_native(Native::Physics.new_revolute_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b,
          flag(collide, false), angle))
      end

      # How far the second Body has turned against the first, in radians, as a
      # Float, matching RevoluteJoint:getJointAngle.
      #
      # === Example
      #
      #   joint.joint_angle # => 0.0
      def joint_angle
        @native.joint_angle
      end

      # How fast the second Body turns against the first, in radians a second,
      # as a Float, matching RevoluteJoint:getJointSpeed.
      #
      # === Example
      #
      #   joint.joint_speed # => 0.0
      def joint_speed
        @native.joint_speed
      end

      # Whether the joint's motor runs, matching RevoluteJoint:isMotorEnabled.
      #
      # === Example
      #
      #   joint.motor_enabled? # => false
      def motor_enabled?
        @native.motor_enabled?
      end

      # Starts or stops the joint's motor, matching
      # RevoluteJoint:setMotorEnabled. Raises TypeError unless +enabled+ is
      # +true+ or +false+.
      #
      # === Example
      #
      #   joint.motor_enabled = true
      def motor_enabled=(enabled)
        @native.set_motor_enabled(enabled)
      end

      # The speed the joint's motor drives at, as a Float, matching
      # RevoluteJoint:getMotorSpeed.
      #
      # === Example
      #
      #   joint.motor_speed # => 0.0
      def motor_speed
        @native.motor_speed
      end

      # Sets the speed the joint's motor drives at, matching
      # RevoluteJoint:setMotorSpeed.
      #
      # === Example
      #
      #   joint.motor_speed = 2
      def motor_speed=(speed)
        @native.set_motor_speed(speed)
      end

      # The most torque the joint's motor applies, as a Float, matching
      # RevoluteJoint:getMaxMotorTorque.
      #
      # === Example
      #
      #   joint.max_motor_torque # => 0.0
      def max_motor_torque
        @native.max_motor_torque
      end

      # Sets the most torque the joint's motor applies, matching
      # RevoluteJoint:setMaxMotorTorque.
      #
      # === Example
      #
      #   joint.max_motor_torque = 100
      def max_motor_torque=(torque)
        @native.set_max_motor_torque(torque)
      end

      # The torque the joint's motor applied over a step, given the inverse of
      # its length in seconds, as a Float, matching
      # RevoluteJoint:getMotorTorque.
      #
      # === Example
      #
      #   joint.motor_torque(60) # => 0.0
      def motor_torque(inv_dt)
        @native.motor_torque(inv_dt)
      end

      # Whether the joint holds its Bodies within its limits, matching
      # RevoluteJoint:areLimitsEnabled.
      #
      # === Example
      #
      #   joint.limits_enabled? # => false
      def limits_enabled?
        @native.limits_enabled?
      end

      # Turns the joint's limits on or off, matching
      # RevoluteJoint:setLimitsEnabled. Raises TypeError unless +enabled+ is
      # +true+ or +false+.
      #
      # === Example
      #
      #   joint.limits_enabled = true
      def limits_enabled=(enabled)
        @native.set_limits_enabled(enabled)
      end

      # The joint's lower limit, as a Float, matching
      # RevoluteJoint:getLowerLimit.
      #
      # === Example
      #
      #   joint.lower_limit # => 0.0
      def lower_limit
        @native.lower_limit
      end

      # Sets the joint's lower limit, matching RevoluteJoint:setLowerLimit.
      #
      # === Example
      #
      #   joint.lower_limit = -1
      def lower_limit=(limit)
        @native.set_lower_limit(limit)
      end

      # The joint's upper limit, as a Float, matching
      # RevoluteJoint:getUpperLimit.
      #
      # === Example
      #
      #   joint.upper_limit # => 0.0
      def upper_limit
        @native.upper_limit
      end

      # Sets the joint's upper limit, matching RevoluteJoint:setUpperLimit.
      #
      # === Example
      #
      #   joint.upper_limit = 1
      def upper_limit=(limit)
        @native.set_upper_limit(limit)
      end

      # The joint's lower and upper limits, as an Array of two Floats,
      # matching RevoluteJoint:getLimits.
      #
      # === Example
      #
      #   lower, upper = joint.limits
      def limits
        @native.limits
      end

      # Sets the joint's lower and upper limits at once, matching
      # RevoluteJoint:setLimits, whose two values rule 6 of
      # doc/contributors/design/translation.md makes one Array.
      #
      # === Example
      #
      #   joint.limits = -1, 1
      def limits=(limits)
        lower, upper = ArgumentCount.several(limits, 2)
        @native.set_limits(lower, upper)
      end

      # The angle between the two Bodies the joint holds as its rest, in
      # radians, as a Float, matching RevoluteJoint:getReferenceAngle.
      #
      # === Example
      #
      #   joint.reference_angle # => 0.0
      def reference_angle
        @native.reference_angle
      end
    end

    # Slows two Bodies' movement against each other, matching LÖVE's
    # FrictionJoint.
    class FrictionJoint < Joint
      # Joins +body1+ and +body2+, matching love.physics.newFrictionJoint
      # (src/modules/physics/box2d/wrap_Physics.cpp, w_newFrictionJoint),
      # with RevoluteJoint.new's forms, but for a reference angle.
      #
      # === Example
      #
      #   Lota::Physics::FrictionJoint.new(a, b, 15, 15, true)
      def self.new(body1, body2, *arguments)
        anchors, collide = Joint.__send__(:anchored, arguments, 2)
        x_a, y_a, x_b, y_b = anchors
        from_native(Native::Physics.new_friction_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b,
          flag(collide, false)))
      end

      # The most force the joint applies, as a Float, matching
      # FrictionJoint:getMaxForce.
      #
      # === Example
      #
      #   joint.max_force # => 0.0
      def max_force
        @native.max_force
      end

      # Sets the most force the joint applies, matching
      # FrictionJoint:setMaxForce.
      #
      # === Example
      #
      #   joint.max_force = 100
      def max_force=(force)
        @native.set_max_force(force)
      end

      # The most torque the joint applies, as a Float, matching
      # FrictionJoint:getMaxTorque.
      #
      # === Example
      #
      #   joint.max_torque # => 0.0
      def max_torque
        @native.max_torque
      end

      # Sets the most torque the joint applies, matching
      # FrictionJoint:setMaxTorque.
      #
      # === Example
      #
      #   joint.max_torque = 100
      def max_torque=(torque)
        @native.set_max_torque(torque)
      end
    end

    # Holds two Bodies together, matching LÖVE's WeldJoint.
    class WeldJoint < Joint
      # Joins +body1+ and +body2+, matching love.physics.newWeldJoint
      # (src/modules/physics/box2d/wrap_Physics.cpp, w_newWeldJoint), with
      # RevoluteJoint.new's forms.
      #
      # === Example
      #
      #   Lota::Physics::WeldJoint.new(a, b, 10, 10, true)
      def self.new(body1, body2, *arguments)
        anchors, collide, angle = Joint.__send__(:anchored, arguments, 2, reference: true)
        x_a, y_a, x_b, y_b = anchors
        from_native(Native::Physics.new_weld_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b,
          flag(collide, false), angle))
      end

      # The joint's spring stiffness, as a Float, matching
      # WeldJoint:getStiffness.
      #
      # === Example
      #
      #   joint.stiffness # => 0.0
      def stiffness
        @native.stiffness
      end

      # Sets the joint's spring stiffness, matching WeldJoint:setStiffness.
      #
      # === Example
      #
      #   joint.stiffness = 10
      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      # The joint's spring damping, as a Float, matching WeldJoint:getDamping.
      #
      # === Example
      #
      #   joint.damping # => 0.0
      def damping
        @native.damping
      end

      # Sets the joint's spring damping, matching WeldJoint:setDamping.
      #
      # === Example
      #
      #   joint.damping = 0.5
      def damping=(damping)
        @native.set_damping(damping)
      end

      # The angle between the two Bodies the joint holds as its rest, in
      # radians, as a Float, matching WeldJoint:getReferenceAngle.
      #
      # === Example
      #
      #   joint.reference_angle # => 0.0
      def reference_angle
        @native.reference_angle
      end
    end

    # Lets two Bodies slide along an axis, matching LÖVE's PrismaticJoint.
    class PrismaticJoint < Joint
      # Joins +body1+ and +body2+ along an axis, matching
      # love.physics.newPrismaticJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newPrismaticJoint), with LÖVE's forms chosen by
      # how many +arguments+ there are: <tt>x, y, ax, ay, collide_connected
      # = false</tt>, both anchors at one point, or <tt>x1, y1, x2, y2, ax,
      # ay, collide_connected = false, reference_angle</tt>.
      #
      # === Example
      #
      #   Lota::Physics::PrismaticJoint.new(a, b, 10, 10, 20, 20, true)
      def self.new(body1, body2, *arguments)
        anchors, collide, angle = Joint.__send__(:anchored, arguments, 4, reference: true)
        x_a, y_a, x_b, y_b, ax, ay = anchors
        from_native(Native::Physics.new_prismatic_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b, ax, ay,
          flag(collide, false), angle))
      end

      # How far the second Body has slid along the axis, in pixels, as a
      # Float, matching PrismaticJoint:getJointTranslation.
      #
      # === Example
      #
      #   joint.joint_translation # => 0.0
      def joint_translation
        @native.joint_translation
      end

      # How fast the second Body slides along the axis, as a Float, matching
      # PrismaticJoint:getJointSpeed.
      #
      # === Example
      #
      #   joint.joint_speed # => 0.0
      def joint_speed
        @native.joint_speed
      end

      # Whether the joint's motor runs, matching
      # PrismaticJoint:isMotorEnabled.
      #
      # === Example
      #
      #   joint.motor_enabled? # => false
      def motor_enabled?
        @native.motor_enabled?
      end

      # Starts or stops the joint's motor, matching
      # PrismaticJoint:setMotorEnabled. Raises TypeError unless +enabled+ is
      # +true+ or +false+.
      #
      # === Example
      #
      #   joint.motor_enabled = true
      def motor_enabled=(enabled)
        @native.set_motor_enabled(enabled)
      end

      # The speed the joint's motor drives at, as a Float, matching
      # PrismaticJoint:getMotorSpeed.
      #
      # === Example
      #
      #   joint.motor_speed # => 0.0
      def motor_speed
        @native.motor_speed
      end

      # Sets the speed the joint's motor drives at, matching
      # PrismaticJoint:setMotorSpeed.
      #
      # === Example
      #
      #   joint.motor_speed = 2
      def motor_speed=(speed)
        @native.set_motor_speed(speed)
      end

      # The most force the joint's motor applies, as a Float, matching
      # PrismaticJoint:getMaxMotorForce.
      #
      # === Example
      #
      #   joint.max_motor_force # => 0.0
      def max_motor_force
        @native.max_motor_force
      end

      # Sets the most force the joint's motor applies, matching
      # PrismaticJoint:setMaxMotorForce.
      #
      # === Example
      #
      #   joint.max_motor_force = 100
      def max_motor_force=(force)
        @native.set_max_motor_force(force)
      end

      # The force the joint's motor applied over a step, given the inverse of
      # its length in seconds, as a Float, matching
      # PrismaticJoint:getMotorForce.
      #
      # === Example
      #
      #   joint.motor_force(60) # => 0.0
      def motor_force(inv_dt)
        @native.motor_force(inv_dt)
      end

      # Whether the joint holds its Bodies within its limits, matching
      # PrismaticJoint:areLimitsEnabled.
      #
      # === Example
      #
      #   joint.limits_enabled? # => false
      def limits_enabled?
        @native.limits_enabled?
      end

      # Turns the joint's limits on or off, matching
      # PrismaticJoint:setLimitsEnabled. Raises TypeError unless +enabled+ is
      # +true+ or +false+.
      #
      # === Example
      #
      #   joint.limits_enabled = true
      def limits_enabled=(enabled)
        @native.set_limits_enabled(enabled)
      end

      # The joint's lower limit, as a Float, matching
      # PrismaticJoint:getLowerLimit.
      #
      # === Example
      #
      #   joint.lower_limit # => 0.0
      def lower_limit
        @native.lower_limit
      end

      # Sets the joint's lower limit, matching PrismaticJoint:setLowerLimit.
      #
      # === Example
      #
      #   joint.lower_limit = -1
      def lower_limit=(limit)
        @native.set_lower_limit(limit)
      end

      # The joint's upper limit, as a Float, matching
      # PrismaticJoint:getUpperLimit.
      #
      # === Example
      #
      #   joint.upper_limit # => 0.0
      def upper_limit
        @native.upper_limit
      end

      # Sets the joint's upper limit, matching PrismaticJoint:setUpperLimit.
      #
      # === Example
      #
      #   joint.upper_limit = 1
      def upper_limit=(limit)
        @native.set_upper_limit(limit)
      end

      # The joint's lower and upper limits, as an Array of two Floats,
      # matching PrismaticJoint:getLimits.
      #
      # === Example
      #
      #   lower, upper = joint.limits
      def limits
        @native.limits
      end

      # Sets the joint's lower and upper limits at once, matching
      # PrismaticJoint:setLimits, whose two values rule 6 of
      # doc/contributors/design/translation.md makes one Array.
      #
      # === Example
      #
      #   joint.limits = -1, 1
      def limits=(limits)
        lower, upper = ArgumentCount.several(limits, 2)
        @native.set_limits(lower, upper)
      end

      # The axis the Bodies slide along, as an Array of its unit vector's x
      # and y in the World's frame, matching PrismaticJoint:getAxis.
      #
      # === Example
      #
      #   ax, ay = joint.axis
      def axis
        @native.axis
      end

      # The angle between the two Bodies the joint holds as its rest, in
      # radians, as a Float, matching PrismaticJoint:getReferenceAngle.
      #
      # === Example
      #
      #   joint.reference_angle # => 0.0
      def reference_angle
        @native.reference_angle
      end
    end

    # Lets a Body roll on another, as a wheel on a car, matching LÖVE's
    # WheelJoint.
    class WheelJoint < Joint
      # Joins +body1+ and +body2+ along an axis, matching
      # love.physics.newWheelJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newWheelJoint), with PrismaticJoint.new's
      # forms, but for a reference angle.
      #
      # === Example
      #
      #   Lota::Physics::WheelJoint.new(a, b, 10, 10, 5, 5, true)
      def self.new(body1, body2, *arguments)
        anchors, collide = Joint.__send__(:anchored, arguments, 4)
        x_a, y_a, x_b, y_b, ax, ay = anchors
        from_native(Native::Physics.new_wheel_joint(body1.__send__(:native), body2.__send__(:native), x_a, y_a, x_b, y_b, ax, ay,
          flag(collide, false)))
      end

      # How far the wheel has moved along the axis, in pixels, as a Float,
      # matching WheelJoint:getJointTranslation.
      #
      # === Example
      #
      #   joint.joint_translation # => 0.0
      def joint_translation
        @native.joint_translation
      end

      # How fast the wheel moves along the axis, as a Float, matching
      # WheelJoint:getJointSpeed.
      #
      # === Example
      #
      #   joint.joint_speed # => 0.0
      def joint_speed
        @native.joint_speed
      end

      # Whether the joint's motor runs, matching WheelJoint:isMotorEnabled.
      #
      # === Example
      #
      #   joint.motor_enabled? # => false
      def motor_enabled?
        @native.motor_enabled?
      end

      # Starts or stops the joint's motor, matching
      # WheelJoint:setMotorEnabled. Raises TypeError unless +enabled+ is
      # +true+ or +false+.
      #
      # === Example
      #
      #   joint.motor_enabled = true
      def motor_enabled=(enabled)
        @native.set_motor_enabled(enabled)
      end

      # The speed the joint's motor drives at, as a Float, matching
      # WheelJoint:getMotorSpeed.
      #
      # === Example
      #
      #   joint.motor_speed # => 0.0
      def motor_speed
        @native.motor_speed
      end

      # Sets the speed the joint's motor drives at, matching
      # WheelJoint:setMotorSpeed.
      #
      # === Example
      #
      #   joint.motor_speed = 2
      def motor_speed=(speed)
        @native.set_motor_speed(speed)
      end

      # The most torque the joint's motor applies, as a Float, matching
      # WheelJoint:getMaxMotorTorque.
      #
      # === Example
      #
      #   joint.max_motor_torque # => 0.0
      def max_motor_torque
        @native.max_motor_torque
      end

      # Sets the most torque the joint's motor applies, matching
      # WheelJoint:setMaxMotorTorque.
      #
      # === Example
      #
      #   joint.max_motor_torque = 100
      def max_motor_torque=(torque)
        @native.set_max_motor_torque(torque)
      end

      # The torque the joint's motor applied over a step, given the inverse of
      # its length in seconds, as a Float, matching WheelJoint:getMotorTorque.
      #
      # === Example
      #
      #   joint.motor_torque(60) # => 0.0
      def motor_torque(inv_dt)
        @native.motor_torque(inv_dt)
      end

      # The suspension's spring stiffness, as #stiffness gives it, as a Float,
      # matching WheelJoint:getSpringStiffness.
      #
      # === Example
      #
      #   joint.spring_stiffness # => 0.0
      def spring_stiffness
        @native.spring_stiffness
      end

      # Sets the suspension's spring stiffness, as #stiffness= does, matching
      # WheelJoint:setSpringStiffness.
      #
      # === Example
      #
      #   joint.spring_stiffness = 10
      def spring_stiffness=(stiffness)
        @native.set_spring_stiffness(stiffness)
      end

      # The suspension's spring damping, as #damping gives it, as a Float,
      # matching WheelJoint:getSpringDamping.
      #
      # === Example
      #
      #   joint.spring_damping # => 0.0
      def spring_damping
        @native.spring_damping
      end

      # Sets the suspension's spring damping, as #damping= does, matching
      # WheelJoint:setSpringDamping.
      #
      # === Example
      #
      #   joint.spring_damping = 0.5
      def spring_damping=(damping)
        @native.set_spring_damping(damping)
      end

      # The joint's spring stiffness, as a Float, matching
      # WheelJoint:getStiffness.
      #
      # === Example
      #
      #   joint.stiffness # => 0.0
      def stiffness
        @native.stiffness
      end

      # Sets the joint's spring stiffness, matching WheelJoint:setStiffness.
      #
      # === Example
      #
      #   joint.stiffness = 10
      def stiffness=(stiffness)
        @native.set_stiffness(stiffness)
      end

      # The joint's spring damping, as a Float, matching
      # WheelJoint:getDamping.
      #
      # === Example
      #
      #   joint.damping # => 0.0
      def damping
        @native.damping
      end

      # Sets the joint's spring damping, matching WheelJoint:setDamping.
      #
      # === Example
      #
      #   joint.damping = 0.5
      def damping=(damping)
        @native.set_damping(damping)
      end

      # The axis the wheel moves along, as an Array of its unit vector's x and
      # y in the World's frame, matching WheelJoint:getAxis.
      #
      # === Example
      #
      #   ax, ay = joint.axis
      def axis
        @native.axis
      end
    end

    # Hangs two Bodies from fixed points on a rope over a pulley, matching
    # LÖVE's PulleyJoint.
    class PulleyJoint < Joint
      # Joins +body1+ and +body2+ over a pulley, matching
      # love.physics.newPulleyJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newPulleyJoint): the two ground anchors, then
      # the two Bodies' anchors, then the ratio, 1 by default, and whether
      # the Bodies collide, as Box2D's pulley defaults to, true.
      #
      # === Example
      #
      #   Lota::Physics::PulleyJoint.new(a, b, 10, 10, 20, 20, 15, 15, 25, 25)
      def self.new(body1, body2, gx1, gy1, gx2, gy2, x1, y1, x2, y2, ratio = 1, collide_connected = nil)
        from_native(Native::Physics.new_pulley_joint(body1.__send__(:native), body2.__send__(:native), gx1, gy1, gx2, gy2, x1, y1, x2, y2,
          ratio, flag(collide_connected, true)))
      end

      # Where the rope hangs from, in the World's coordinates, as an Array of
      # the first anchor's x and y and the second's, matching
      # PulleyJoint:getGroundAnchors.
      #
      # === Example
      #
      #   x1, y1, x2, y2 = joint.ground_anchors
      def ground_anchors
        @native.ground_anchors
      end

      # The length of the rope from the first ground anchor to the first Body,
      # in pixels, as a Float, matching PulleyJoint:getLengthA.
      #
      # === Example
      #
      #   joint.length_a # => 10.0
      def length_a
        @native.length_a
      end

      # The length of the rope from the second ground anchor to the second
      # Body, in pixels, as a Float, matching PulleyJoint:getLengthB.
      #
      # === Example
      #
      #   joint.length_b # => 10.0
      def length_b
        @native.length_b
      end

      # How much the second side moves for each unit the first does, as a
      # Float, matching PulleyJoint:getRatio.
      #
      # === Example
      #
      #   joint.ratio # => 1.0
      def ratio
        @native.ratio
      end
    end

    # Links two Joints, so one drives the other, matching LÖVE's GearJoint.
    class GearJoint < Joint
      # Links +joint1+ and +joint2+, each a RevoluteJoint or a
      # PrismaticJoint, matching love.physics.newGearJoint
      # (src/modules/physics/box2d/wrap_Physics.cpp, w_newGearJoint).
      #
      # === Example
      #
      #   Lota::Physics::GearJoint.new(slider1, slider2, 1, true)
      def self.new(joint1, joint2, ratio = 1, collide_connected = nil)
        from_native(Native::Physics.new_gear_joint(joint1.__send__(:native), joint2.__send__(:native), ratio,
          flag(collide_connected, false)))
      end

      # How far the second joint moves for each unit the first moves, as a
      # Float, matching GearJoint:getRatio.
      #
      # === Example
      #
      #   joint.ratio # => 1.0
      def ratio
        @native.ratio
      end

      # Sets how far the second joint moves for each unit the first moves,
      # matching GearJoint:setRatio.
      #
      # === Example
      #
      #   joint.ratio = 2
      def ratio=(ratio)
        @native.set_ratio(ratio)
      end

      # The two Joints the gear links, as an Array, matching
      # GearJoint:getJoints.
      #
      # === Example
      #
      #   first, second = gear.joints
      def joints
        @native.joints.map { |joint| Physics.__send__(:joint, joint) }
      end
    end

    # Keeps two Bodies at most a length apart, matching LÖVE's RopeJoint.
    class RopeJoint < Joint
      # Joins +body1+ at +x1+, +y1+ to +body2+ at +x2+, +y2+, matching
      # love.physics.newRopeJoint (src/modules/physics/box2d/
      # wrap_Physics.cpp, w_newRopeJoint).
      #
      # === Example
      #
      #   Lota::Physics::RopeJoint.new(a, b, 10, 10, 20, 20, 50, true)
      def self.new(body1, body2, x1, y1, x2, y2, max_length, collide_connected = nil)
        from_native(Native::Physics.new_rope_joint(body1.__send__(:native), body2.__send__(:native), x1, y1, x2, y2, max_length,
          flag(collide_connected, false)))
      end

      # The most the joint lets its anchors apart, in pixels, as a Float,
      # matching RopeJoint:getMaxLength.
      #
      # === Example
      #
      #   joint.max_length # => 50.0
      def max_length
        @native.max_length
      end

      # Sets the most the joint lets its anchors apart, matching
      # RopeJoint:setMaxLength.
      #
      # === Example
      #
      #   joint.max_length = 80
      def max_length=(length)
        @native.set_max_length(length)
      end
    end

    # Moves one Body relative to another, matching LÖVE's MotorJoint.
    class MotorJoint < Joint
      # Joins +body1+ and +body2+, matching love.physics.newMotorJoint
      # (src/modules/physics/box2d/wrap_Physics.cpp, w_newMotorJoint), with
      # Box2D's defaults unless a +correction_factor+ is given.
      #
      # === Example
      #
      #   Lota::Physics::MotorJoint.new(a, b, 1)
      def self.new(body1, body2, correction_factor = nil, collide_connected = nil)
        ArgumentCount.none_after(2, collide_connected.nil?) if correction_factor.nil?
        from_native(Native::Physics.new_motor_joint(body1.__send__(:native), body2.__send__(:native), correction_factor,
          flag(collide_connected, false)))
      end

      # The offset the joint drives the second Body to, in the first Body's
      # frame, as an Array of its x and y, matching
      # MotorJoint:getLinearOffset.
      #
      # === Example
      #
      #   x, y = joint.linear_offset
      def linear_offset
        @native.linear_offset
      end

      # Sets the offset the joint drives the second Body to, matching
      # MotorJoint:setLinearOffset, whose two values rule 6 of
      # doc/contributors/design/translation.md makes one Array.
      #
      # === Example
      #
      #   joint.linear_offset = 10, 0
      def linear_offset=(offset)
        x, y = ArgumentCount.several(offset, 2)
        @native.set_linear_offset(x, y)
      end

      # The angle the joint turns the second Body to, relative to the first,
      # in radians, as a Float, matching MotorJoint:getAngularOffset.
      #
      # === Example
      #
      #   joint.angular_offset # => 0.0
      def angular_offset
        @native.angular_offset
      end

      # Sets the angle the joint turns the second Body to, matching
      # MotorJoint:setAngularOffset.
      #
      # === Example
      #
      #   joint.angular_offset = Math::PI
      def angular_offset=(offset)
        @native.set_angular_offset(offset)
      end

      # The most force the joint applies, as a Float, matching
      # MotorJoint:getMaxForce.
      #
      # === Example
      #
      #   joint.max_force # => 0.0
      def max_force
        @native.max_force
      end

      # Sets the most force the joint applies, matching
      # MotorJoint:setMaxForce.
      #
      # === Example
      #
      #   joint.max_force = 100
      def max_force=(force)
        @native.set_max_force(force)
      end

      # The most torque the joint applies, as a Float, matching
      # MotorJoint:getMaxTorque.
      #
      # === Example
      #
      #   joint.max_torque # => 0.0
      def max_torque
        @native.max_torque
      end

      # Sets the most torque the joint applies, matching
      # MotorJoint:setMaxTorque.
      #
      # === Example
      #
      #   joint.max_torque = 100
      def max_torque=(torque)
        @native.set_max_torque(torque)
      end

      # How much of the error in position the joint corrects each step, from 0
      # to 1, as a Float, matching MotorJoint:getCorrectionFactor.
      #
      # === Example
      #
      #   joint.correction_factor # => 0.3
      def correction_factor
        @native.correction_factor
      end

      # Sets how much of the error in position the joint corrects each step,
      # matching MotorJoint:setCorrectionFactor.
      #
      # === Example
      #
      #   joint.correction_factor = 0.5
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
