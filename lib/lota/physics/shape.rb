# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    class Shape < Object
      # The Shape that wraps +native+, one for each engine Shape while it
      # lives.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        shape = allocate
        shape.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, shape)
        shape
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # Marks the deprecated form of the factory +name+ that takes no Body,
      # as luax_optbodyforshape marks it (src/modules/physics/box2d/
      # wrap_Physics.cpp:298-305) when the factory's first argument is
      # neither +nil+ nor one of LÖVE's objects, and prints its notice once,
      # naming the caller's line, which +locations+ gives. Each factory
      # reads a Body first otherwise, which must then be a Body.
      private_class_method def self.mark_without_body(name, locations)
        Deprecation.mark(name, :functionvariant, :replaced, "variant with Body parameter",
          where: Deprecation.where(locations))
      end

      # Raises LÖVE's error for a count of numbers that no form of a factory
      # takes (wrap_Physics.cpp:334-335), after the one that asking a
      # destroyed +body+ for its mass raises, since LÖVE checks the Body
      # first.
      private_class_method def self.refuse_count(body)
        body&.mass
        raise "Incorrect number of parameters"
      end

      # SPDX-SnippetEnd

      # The engine's Body of +first+, a factory's Body argument, which
      # luax_checkbody refuses when it is nil (wrap_Physics.cpp:298-305).
      private_class_method def self.body_of(first)
        raise TypeError, "wrong argument type NilClass (expected Lota::Physics::Body)" if first.nil?

        first.__send__(:native)
      end

      def body
        body = native.body
        body && Body.__send__(:from_native, body)
      end

      def get_type
        native.get_type.to_sym
      end

      def child_count
        native.child_count
      end

      def radius
        native.radius
      end

      def sensor?
        native.sensor?
      end

      def sensor=(sensor)
        native.set_sensor(sensor)
      end

      def density
        native.density
      end

      def density=(density)
        native.set_density(density)
      end

      def friction
        native.friction
      end

      def friction=(friction)
        native.set_friction(friction)
      end

      def restitution
        native.restitution
      end

      def restitution=(restitution)
        native.set_restitution(restitution)
      end

      def category
        native.category
      end

      def category=(categories)
        given = categories.is_a?(Array) ? categories : [categories]
        native.set_category(ListArgument.values(given).flatten)
      end

      def mask
        native.mask
      end

      def mask=(masks)
        given = masks.is_a?(Array) ? masks : [masks]
        native.set_mask(ListArgument.values(given).flatten)
      end

      def group_index
        native.group_index
      end

      def group_index=(index)
        native.set_group_index(index)
      end

      def filter_data
        native.filter_data
      end

      def filter_data=(filter_data)
        categories, mask, group = ArgumentCount.several(filter_data, 3)
        native.set_filter_data(categories, mask, group)
      end

      def shape
        Deprecation.mark("Lota::Physics::Shape#shape", :method, :noreplacement, nil,
          where: Deprecation.where(caller_locations(1, 1)))
        self
      end

      def test_point(x, y, angle = nil, px = nil, py = nil)
        ArgumentCount.none_after(2, px.nil? && py.nil?) if angle.nil?
        native.test_point(x, y, angle, px, py)
      end

      def ray_cast(x1, y1, x2, y2, max_fraction, *arguments)
        ArgumentCount.check(arguments.size + 5, 5..9)
        ArgumentCount.none_after(6, arguments.drop(2).all?(&:nil?)) if arguments[1].nil?
        native.ray_cast([x1, y1, x2, y2, max_fraction], arguments)
      end

      def compute_aabb(x, y, angle, child = nil)
        native.compute_aabb(x, y, angle, child.nil? ? 1 : child)
      end

      def bounding_box(child = nil)
        native.bounding_box(child.nil? ? 1 : child)
      end

      def compute_mass(density)
        native.compute_mass(density)
      end

      def mass_data
        native.mass_data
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
    end

    class CircleShape < Shape
      def self.new(first, *arguments)
        if first.nil? || first.is_a?(Object)
          body = Shape.__send__(:body_of, first)
          numbers = arguments
        else
          mark_without_body("Lota::Physics::CircleShape.new", caller_locations(1, 1))
          numbers = [first, *arguments]
        end
        case numbers
        in [radius] then from_native(Native::Physics.new_circle_shape_at_origin(body, radius))
        in [x, y, radius] then from_native(Native::Physics.new_circle_shape(body, x, y, radius))
        else refuse_count(body)
        end
      end

      def radius=(radius)
        @native.set_radius(radius)
      end

      def point
        @native.point
      end

      def point=(point)
        x, y = ArgumentCount.several(point, 2)
        @native.set_point(x, y)
      end
    end

    class PolygonShape < Shape
      def self.new(first, *coordinates)
        if first.nil? || first.is_a?(Object)
          body = Shape.__send__(:body_of, first)
          numbers = coordinates
        else
          mark_without_body("Lota::Physics::PolygonShape.new", caller_locations(1, 1))
          numbers = [first, *coordinates]
        end
        from_native(Native::Physics.new_polygon_shape(body, ListArgument.values(numbers, body ? 1 : 0).flatten))
      end

      def points
        @native.points
      end

      def validate
        @native.validate
      end
    end

    class EdgeShape < Shape
      def self.new(first, *arguments)
        if first.nil? || first.is_a?(Object)
          body = Shape.__send__(:body_of, first)
          numbers = arguments
        else
          mark_without_body("Lota::Physics::EdgeShape.new", caller_locations(1, 1))
          numbers = [first, *arguments]
        end
        ArgumentCount.check(arguments.size + 1, body ? 5..9 : 4..8)
        ArgumentCount.none_after(body ? 5 : 4, numbers.drop(5).all?(&:nil?)) if numbers[4].nil?
        from_native(Native::Physics.new_edge_shape(body, numbers))
      end

      def points
        @native.points
      end

      def next_vertex
        @native.next_vertex
      end

      def next_vertex=(vertex)
        x, y = ArgumentCount.several(vertex, 2)
        @native.set_next_vertex(x, y)
      end

      def previous_vertex
        @native.previous_vertex
      end

      def previous_vertex=(vertex)
        x, y = ArgumentCount.several(vertex, 2)
        @native.set_previous_vertex(x, y)
      end
    end

    class ChainShape < Shape
      def self.new(first, *arguments)
        if first.nil? || first.is_a?(Object)
          body = Shape.__send__(:body_of, first)
          loop = arguments.first #: bool
          coordinates = arguments.drop(1)
        else
          mark_without_body("Lota::Physics::ChainShape.new", caller_locations(1, 1))
          loop = first
          coordinates = arguments
        end
        from_native(Native::Physics.new_chain_shape(body, loop, ListArgument.values(coordinates, body ? 2 : 1).flatten))
      end

      def points
        @native.points
      end

      def vertex_count
        @native.vertex_count
      end

      def point(index)
        @native.point(index)
      end

      def child_edge(index)
        Deprecation.mark("Lota::Physics::ChainShape#child_edge", :method, :noreplacement, nil,
          where: Deprecation.where(caller_locations(1, 1)))
        EdgeShape.__send__(:from_native, @native.child_edge(index))
      end

      def next_vertex
        @native.next_vertex
      end

      def next_vertex=(vertex)
        x, y = ArgumentCount.several(vertex, 2)
        @native.set_next_vertex(x, y)
      end

      def previous_vertex
        @native.previous_vertex
      end

      def previous_vertex=(vertex)
        x, y = ArgumentCount.several(vertex, 2)
        @native.set_previous_vertex(x, y)
      end
    end

    module RectangleShape
      def self.===(object)
        case object
        when PolygonShape then true
        else false
        end
      end

      def self.new(first, *arguments)
        if first.nil? || first.is_a?(Object)
          body = Shape.__send__(:body_of, first)
          numbers = arguments
        else
          Shape.__send__(:mark_without_body, "Lota::Physics::RectangleShape.new", caller_locations(1, 1))
          numbers = [first, *arguments]
        end
        shape = case numbers
        in [width, height] then Native::Physics.new_rectangle_shape_at_origin(body, width, height)
        in [x, y, width, height] then Native::Physics.new_rectangle_shape(body, x, y, width, height)
        in [x, y, width, height, angle] then Native::Physics.new_rectangle_shape(body, x, y, width, height, angle)
        else Shape.__send__(:refuse_count, body)
        end
        PolygonShape.__send__(:from_native, shape)
      end
    end

    module Fixture
      def self.===(object)
        case object
        when Shape then true
        else false
        end
      end

      def self.new(body, shape, density = nil)
        Deprecation.mark("Lota::Physics::Fixture.new", :function, :replaced,
          "Lota::Physics::Circle/Rectangle/Polygon/Edge/ChainShape.new", where: Deprecation.where(caller_locations(1, 1)))
        native = Native::Physics.new_fixture(body.__send__(:native), shape.__send__(:native), density.nil? ? 1 : density)
        Physics.__send__(:shape, native)
      end
    end
  end
end
