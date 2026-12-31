# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class SpriteBatch < Object
      # Wraps a SpriteBatch the engine made.
      private_class_method def self.from_native(native)
        batch = allocate
        batch.instance_variable_set(:@native, native)
        batch
      end

      def self.new(texture, size = nil, *usage)
        raise ArgumentError, "wrong number of arguments (given #{usage.size + 2}, expected 1..3)" if usage.size > 1
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        from_native(Native::Graphics.new_sprite_batch(texture.__send__(:native), size, usage.empty? ? nil : EnumName.of(usage.first)))
      end

      # :call-seq:
      #   add(x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add(quad, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add(transform)
      #   add(quad, transform)
      def add(quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil, kx = nil,
        ky = (no_ky = true) && nil
      )
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        @native.add(native_quad, placement)
      end

      def set(index, quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
        kx = nil, ky = (no_ky = true) && nil
      )
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        @native.set(index, native_quad, placement)
      end

      # :call-seq:
      #   add_layer(layer, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add_layer(layer, quad, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add_layer(layer, transform)
      #   add_layer(layer, quad, transform)
      def add_layer(layer, quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
        kx = nil, ky = (no_ky = true) && nil
      )
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        @native.add_layer(layer, native_quad, placement)
      end

      def layer=(sprite)
        values = sprite.is_a?(Array) ? sprite : [sprite]
        if values.size < 2 || values.size > 12
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2..12)"
        end

        index, layer, quad, x, y, r, sx, sy, ox, oy, kx, ky = values
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, values.size < 4, values.size < 5,
          values.size < 12)
        @native.set_layer(index, layer, native_quad, placement)
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # The engine's quad, or +nil+, and the placement after it, as
      # w_SpriteBatch_add_or_set and w_SpriteBatch_addLayer_or_setLayer
      # read them (src/modules/graphics/wrap_SpriteBatch.cpp:36-83): a
      # Quad or none, then a Lota::Math::Transform, whose engine object
      # goes as it is, or the numbers luax_checkstandardtransform
      # (wrap_SpriteBatch.h:32-64) reads in its place. A +nil+ in place of
      # the quad, with anything after it, is a missing quad.
      private def quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        if quad.is_a?(Math::Transform)
          ArgumentCount.refuse_after(1) unless no_x
          return [nil, quad.native]
        end

        raise TypeError, "wrong argument type nil (expected Lota::Graphics::Quad)" if quad.nil? && !x.nil?
        if x.is_a?(Math::Transform)
          ArgumentCount.refuse_after(2) unless no_y
          return [Graphics.__send__(:transform_quad, quad).native, x.native]
        end

        [quad.is_a?(Quad) ? quad.native : nil, Graphics.__send__(:placement_after, quad, x, y, r, sx, sy, ox, oy, kx, ky, no_ky)]
      end

      # SPDX-SnippetEnd

      #--
      def clear
        @native.clear
      end

      def flush
        @native.flush
      end

      def texture=(texture)
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        @native.set_texture(texture.native)
      end

      def texture
        Texture.__send__(:from_native, @native.texture)
      end

      def color=(color)
        ArgumentCount.check(color.size, 3..4) if color.is_a?(::Array) && color.size > 4
        Graphics.__send__(:color_components, color, "Lota::Graphics::SpriteBatch#color=") do |red, green, blue, alpha|
          @native.set_color(red, green, blue, alpha)
        end
      end

      def color
        @native.color
      end

      def count
        @native.count
      end

      def buffer_size
        @native.buffer_size
      end

      def draw_range=(range)
        if range.nil?
          @native.set_draw_range
        else
          values = Array(range)
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2)" unless values.size == 2

          ArgumentCount.none_after(1, values.last.nil?) if values.first.nil?
          @native.set_draw_range(values.fetch(0), values.fetch(1))
        end
      end

      def draw_range
        @native.draw_range #: [Integer, Integer] | []
      end

      def attach_attribute(name, source)
        return @native.attach_buffer(name, source.native) if source.is_a?(GraphicsBuffer)

        raise TypeError, "wrong argument type #{source.class} (expected Lota::Graphics::Mesh)" unless source.is_a?(Mesh)

        @native.attach_mesh(name, source.native)
      end
    end
  end
end
