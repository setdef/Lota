# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class ParticleSystem < Object
      # Wraps a ParticleSystem the engine made.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        system = allocate
        system.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, system)
        system
      end

      def self.new(texture, size = nil)
        Native::Graphics.check_created
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        from_native(Native::Graphics.new_particle_system(texture.__send__(:native), size))
      end

      def initialize_copy(system)
        super
        @native = system.native.clone
        @native.instance_variable_set(:@lota, self)
      end

      def texture=(texture)
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        @native.set_texture(texture.native)
      end

      def texture
        Texture.__send__(:from_native, @native.texture)
      end

      def buffer_size=(size)
        @native.set_buffer_size(size)
      end

      def buffer_size
        @native.buffer_size
      end

      def insert_mode=(mode)
        @native.set_insert_mode(EnumName.of(mode))
      end

      def insert_mode
        @native.insert_mode.to_sym
      end

      def emission_rate=(rate)
        @native.set_emission_rate(rate)
      end

      def emission_rate
        @native.emission_rate
      end

      def emitter_lifetime=(lifetime)
        @native.set_emitter_lifetime(lifetime)
      end

      def emitter_lifetime
        @native.emitter_lifetime
      end

      def particle_lifetime=(lifetime)
        min, max = range(lifetime)
        @native.set_particle_lifetime(min, max)
      end

      def particle_lifetime
        @native.particle_lifetime
      end

      def position=(position)
        x, y = pair(position)
        @native.set_position(x, y)
      end

      def position
        @native.position
      end

      def move_to(x, y)
        @native.move_to(x, y)
      end

      def emission_area=(area)
        values = ArgumentCount.written(area, 1..5)
        distribution = values[0]
        @native.set_emission_area(distribution.nil? ? nil : EnumName.of(distribution), Lua.opt_number(values[1]),
          Lua.opt_number(values[2]), Lua.opt_number(values[3], 0.0), values[4] == true)
      end

      def emission_area
        distribution, dx, dy, angle, outward = @native.emission_area
        [distribution.to_sym, dx, dy, angle, outward]
      end

      def direction=(direction)
        @native.set_direction(direction)
      end

      def direction
        @native.direction
      end

      def spread=(spread)
        @native.set_spread(spread)
      end

      def spread
        @native.spread
      end

      def speed=(speed)
        min, max = range(speed)
        @native.set_speed(min, max)
      end

      def speed
        @native.speed
      end

      def linear_acceleration=(acceleration)
        values = acceleration.is_a?(Array) ? acceleration : [acceleration]
        unless values.size.between?(2, 4)
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2..4)"
        end

        @native.set_linear_acceleration(values.fetch(0), values.fetch(1), values[2], values[3])
      end

      def linear_acceleration
        @native.linear_acceleration
      end

      def radial_acceleration=(acceleration)
        min, max = range(acceleration)
        @native.set_radial_acceleration(min, max)
      end

      def radial_acceleration
        @native.radial_acceleration
      end

      def tangential_acceleration=(acceleration)
        min, max = range(acceleration)
        @native.set_tangential_acceleration(min, max)
      end

      def tangential_acceleration
        @native.tangential_acceleration
      end

      def linear_damping=(damping)
        min, max = range(damping)
        @native.set_linear_damping(min, max)
      end

      def linear_damping
        @native.linear_damping
      end

      def sizes=(sizes)
        @native.set_sizes(sizes.is_a?(Array) ? sizes : [sizes])
      end

      def sizes
        @native.sizes
      end

      def size_variation=(variation)
        @native.set_size_variation(variation)
      end

      def size_variation
        @native.size_variation
      end

      def rotation=(rotation)
        min, max = range(rotation)
        @native.set_rotation(min, max)
      end

      def rotation
        @native.rotation
      end

      def spin=(spin)
        start, finish = range(spin)
        @native.set_spin(start, finish)
      end

      def spin
        @native.spin
      end

      def spin_variation=(variation)
        @native.set_spin_variation(variation)
      end

      def spin_variation
        @native.spin_variation
      end

      def offset=(offset)
        x, y = pair(offset)
        @native.set_offset(x, y)
      end

      def offset
        @native.offset
      end

      def colors=(colors)
        values = colors.is_a?(Array) ? colors : [colors]
        @native.set_colors(values, values.first.is_a?(Array))
      end

      def colors
        @native.colors
      end

      def quads=(quads)
        list = quads.is_a?(Array) ? quads : [quads]
        list.each do |quad|
          raise TypeError, "wrong argument type #{quad.class} (expected Lota::Graphics::Quad)" unless quad.is_a?(Quad)
        end
        natives = list.map do |quad|
          # A Symbol's proc calls only public methods, and native is protected.
          quad.native
        end
        @native.set_quads(natives)
      end

      def quads
        @native.quads.map { |quad| Quad.__send__(:from_native, quad) }
      end

      def relative_rotation=(enable)
        raise TypeError, "wrong argument type #{enable.class} (expected true or false)" unless enable == true || enable == false

        @native.set_relative_rotation(enable)
      end

      def relative_rotation?
        @native.relative_rotation?
      end

      def count
        @native.count
      end

      def start
        @native.start
      end

      def stop
        @native.stop
      end

      def pause
        @native.pause
      end

      def reset
        @native.reset
      end

      def emit(count)
        @native.emit(count)
      end

      def active?
        @native.active?
      end

      def paused?
        @native.paused?
      end

      def stopped?
        @native.stopped?
      end

      def update(dt)
        @native.update(dt)
      end

      # The least and the most a writer of a range takes, as two values or
      # an Array; one value is both.
      private def range(value)
        values = value.is_a?(Array) ? value : [value]
        raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 1..2)" unless values.size.between?(1, 2)

        [values.fetch(0), values[1]]
      end

      # The two numbers of a writer that takes exactly two, as two values or
      # an Array.
      private def pair(value)
        values = value.is_a?(Array) ? value : [value]
        raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2)" unless values.size == 2

        [values.fetch(0), values.fetch(1)]
      end
    end
  end
end
