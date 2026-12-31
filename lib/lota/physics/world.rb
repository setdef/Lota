# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    class World < Object
      # The World that wraps +native+, one for each engine World while it
      # lives, as LÖVE pushes one Lua value for each.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        world = allocate
        world.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, world)
        world
      end

      def self.new(gx = 0, gy = 0, sleep = true)
        from_native(Native::Physics.new_world(gx, gy, sleep))
      end

      def update(dt, velocity_iterations = nil, position_iterations = nil)
        @native.update(dt, velocity_iterations, position_iterations)
      end

      def callbacks
        @native.callbacks
      end

      def callbacks=(callbacks)
        given = ArgumentCount.written(callbacks, 0..4)
        given.each { |callable| check_callable(callable) }
        @native.set_callbacks(Array.new(4) { |index| contact_function(given[index]) })
      end

      def contact_filter
        @native.contact_filter
      end

      def contact_filter=(filter)
        check_callable(filter)
        @native.set_contact_filter(filter && contact_filter_function(filter))
      end

      def bodies
        @native.bodies.map { |body| Body.__send__(:from_native, body) }
      end

      def body_count
        @native.body_count
      end

      def joints
        @native.joints.map { |joint| Physics.__send__(:joint, joint) }
      end

      def joint_count
        @native.joint_count
      end

      def contacts
        @native.contacts.map { |contact| Contact.__send__(:from_native, contact) }
      end

      def contact_count
        @native.contact_count
      end

      def gravity
        @native.gravity
      end

      def gravity=(gravity)
        x, y = ArgumentCount.several(gravity, 2)
        @native.set_gravity(x, y)
      end

      def translate_origin(x, y)
        @native.translate_origin(x, y)
      end

      def sleeping_allowed?
        @native.sleeping_allowed?
      end

      def sleeping_allowed=(allowed)
        @native.set_sleeping_allowed(allowed)
      end

      def locked?
        @native.locked?
      end

      def shapes_in_area(x1, y1, x2, y2, mask = nil)
        @native.shapes_in_area(x1, y1, x2, y2, mask).map { |shape| Physics.__send__(:shape, shape) }
      end

      def query_shapes_in_area(x1, y1, x2, y2, *arguments)
        call = proc { |shape, *rest| yield Physics.__send__(:shape, shape), *rest } if block_given?
        @native.query_shapes_in_area(x1, y1, x2, y2, [call, *arguments])
      end

      def query_bounding_box(x1, y1, x2, y2, *, &)
        Deprecation.mark("Lota::Physics::World#query_bounding_box", :method, :renamed,
          "Lota::Physics::World#query_shapes_in_area", where: Deprecation.where(caller_locations(1, 1)))
        query_shapes_in_area(x1, y1, x2, y2, *, &)
      end

      def ray_cast(x1, y1, x2, y2, *arguments)
        call = proc { |shape, *rest| yield Physics.__send__(:shape, shape), *rest } if block_given?
        @native.ray_cast(x1, y1, x2, y2, [call, *arguments])
      end

      def ray_cast_any(x1, y1, x2, y2, mask = nil)
        hit(@native.ray_cast_any(x1, y1, x2, y2, mask))
      end

      def ray_cast_closest(x1, y1, x2, y2, mask = nil)
        hit(@native.ray_cast_closest(x1, y1, x2, y2, mask))
      end

      def destroyed?
        @native.destroyed?
      end

      def destroy
        @native.destroy
      end

      # Raises TypeError for a callback that is neither nil nor answers
      # call, where LÖVE's luaL_checktype raises for one that is not a
      # function.
      private def check_callable(callable)
        return if callable.nil? || callable.respond_to?(:call)

        raise TypeError, "wrong argument type #{callable.class} (expected an object that answers call)"
      end

      # The callable and the lambda the engine calls for it, or +nil+ for
      # none. The lambda wraps the engine's Shapes and Contact in Lota's
      # classes, and passes +callable+ as many of them, and of the
      # impulses, as it declares (doc/contributors/design/game.md), which it
      # reads once.
      private def contact_function(callable)
        return unless callable

        parameters = Callbacks.parameters(callable)
        receiver = callable #: ::Object & _Callable
        call = lambda do |a, b, contact, *impulses|
          arguments = [Physics.__send__(:shape, a), Physics.__send__(:shape, b), Contact.__send__(:from_native, contact), *impulses]
          receiver.call(*Callbacks.declared(parameters, arguments))
        end
        [callable, call]
      end

      # The filter and the lambda the engine calls for it, as
      # #contact_function makes them, with the two Shapes.
      private def contact_filter_function(filter)
        parameters = Callbacks.parameters(filter)
        receiver = filter #: ::Object & _Callable
        [filter, -> (a, b) { receiver.call(*Callbacks.declared(parameters, [Physics.__send__(:shape, a), Physics.__send__(:shape, b)])) }]
      end

      # A ray's hit, with its Shape wrapped.
      private def hit(results)
        results.map { |value| value.is_a?(Native::Shape) ? Physics.__send__(:shape, value) : value } #: [Shape, Float, Float, Float, Float, Float] | []
      end
    end
  end
end
