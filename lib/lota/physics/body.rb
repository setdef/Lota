# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    class Body < Object
      # The Body that wraps +native+, one for each engine Body while it
      # lives.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        body = allocate
        body.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, body)
        body
      end

      def self.new(world, x = 0, y = 0, type = nil)
        from_native(Native::Physics.new_body(world.__send__(:native), x, y, type && EnumName.of(type)))
      end

      def x
        @native.x
      end

      def y
        @native.y
      end

      def x=(x)
        @native.set_x(x)
      end

      def y=(y)
        @native.set_y(y)
      end

      def position
        @native.position
      end

      def position=(position)
        x, y = ArgumentCount.several(position, 2)
        @native.set_position(x, y)
      end

      def angle
        @native.angle
      end

      def angle=(angle)
        @native.set_angle(angle)
      end

      def transform
        @native.transform
      end

      def transform=(transform)
        x, y, angle = ArgumentCount.several(transform, 3)
        @native.set_transform(x, y, angle)
      end

      def kinematic_state
        @native.kinematic_state
      end

      def kinematic_state=(state)
        x, y, angle, dx, dy, da = ArgumentCount.several(state, 6)
        @native.set_kinematic_state(x, y, angle, dx, dy, da)
      end

      def get_type
        @native.get_type.to_sym
      end

      def set_type(type)
        @native.set_type(EnumName.of(type))
      end

      def active?
        @native.active?
      end

      def awake?
        @native.awake?
      end

      def active=(active)
        @native.set_active(active)
      end

      def awake=(awake)
        @native.set_awake(awake)
      end

      def bullet?
        @native.bullet?
      end

      def bullet=(bullet)
        @native.set_bullet(bullet)
      end

      def fixed_rotation?
        @native.fixed_rotation?
      end

      def fixed_rotation=(fixed)
        @native.set_fixed_rotation(fixed)
      end

      def sleeping_allowed?
        @native.sleeping_allowed?
      end

      def sleeping_allowed=(allowed)
        @native.set_sleeping_allowed(allowed)
      end

      def touching?(other)
        @native.touching?(other.native)
      end

      def world
        World.__send__(:from_native, @native.world)
      end

      def shape
        Physics.__send__(:shape, @native.shape)
      end

      def shapes
        @native.shapes.map { |shape| Physics.__send__(:shape, shape) }
      end

      def fixtures
        Deprecation.mark("Lota::Physics::Body#fixtures", :method, :replaced, "Lota::Physics::Body#shapes",
          where: Deprecation.where(caller_locations(1, 1)))
        shapes
      end

      def joints
        @native.joints.map { |joint| Physics.__send__(:joint, joint) }
      end

      def contacts
        @native.contacts.map { |contact| Contact.__send__(:from_native, contact) }
      end

      def local_center
        @native.local_center
      end

      def world_center
        @native.world_center
      end

      def local_point(x, y)
        @native.local_point(x, y)
      end

      def world_point(x, y)
        @native.world_point(x, y)
      end

      def local_points(*coordinates)
        @native.local_points(coordinates)
      end

      def world_points(*coordinates)
        @native.world_points(coordinates)
      end

      def world_vector(x, y)
        @native.world_vector(x, y)
      end

      def local_vector(x, y)
        @native.local_vector(x, y)
      end

      def linear_velocity_from_world_point(x, y)
        @native.linear_velocity_from_world_point(x, y)
      end

      def linear_velocity_from_local_point(x, y)
        @native.linear_velocity_from_local_point(x, y)
      end

      def mass
        @native.mass
      end

      def mass=(mass)
        @native.set_mass(mass)
      end

      def inertia
        @native.inertia
      end

      def inertia=(inertia)
        @native.set_inertia(inertia)
      end

      def mass_data
        @native.mass_data
      end

      def mass_data=(mass_data)
        x, y, mass, inertia = ArgumentCount.several(mass_data, 4)
        @native.set_mass_data(x, y, mass, inertia)
      end

      def reset_mass_data
        @native.reset_mass_data
      end

      def custom_mass_data?
        @native.custom_mass_data?
      end

      def angular_damping
        @native.angular_damping
      end

      def angular_damping=(damping)
        @native.set_angular_damping(damping)
      end

      def angular_velocity
        @native.angular_velocity
      end

      def angular_velocity=(velocity)
        @native.set_angular_velocity(velocity)
      end

      def gravity_scale
        @native.gravity_scale
      end

      def gravity_scale=(scale)
        @native.set_gravity_scale(scale)
      end

      def linear_damping
        @native.linear_damping
      end

      def linear_damping=(damping)
        @native.set_linear_damping(damping)
      end

      def linear_velocity
        @native.linear_velocity
      end

      def linear_velocity=(velocity)
        x, y = ArgumentCount.several(velocity, 2)
        @native.set_linear_velocity(x, y)
      end

      def apply_force(fx, fy, *arguments)
        ArgumentCount.check(arguments.size + 2, 2..5)
        @native.apply_force(fx, fy, arguments)
      end

      def apply_linear_impulse(jx, jy, *arguments)
        ArgumentCount.check(arguments.size + 2, 2..5)
        @native.apply_linear_impulse(jx, jy, arguments)
      end

      def apply_angular_impulse(impulse, awake = true)
        @native.apply_angular_impulse(impulse, awake)
      end

      def apply_torque(torque, awake = true)
        @native.apply_torque(torque, awake)
      end

      def user_data
        @native.user_data
      end

      def user_data=(value)
        @native.set_user_data(value)
      end

      def destroyed?
        @native.destroyed?
      end

      def destroy
        @native.destroy
      end
    end
  end
end
