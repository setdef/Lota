# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Quad < Object
      # Wraps a Quad the engine made.
      private_class_method def self.from_native(native)
        quad = allocate
        quad.instance_variable_set(:@native, native)
        quad
      end

      # :call-seq:
      #   new(x, y, w, h, texture)
      #   new(x, y, w, h, layer, texture)
      #   new(x, y, w, h, sw, sh)
      #   new(x, y, w, h, layer, sw, sh)
      def self.new(x, y, w, h, first, second = (no_second = true) && nil, third = (no_third = true) && nil)
        native = if first.is_a?(Texture)
          ArgumentCount.none_after(5, no_second)
          Native::Graphics.new_quad_of_texture(1, [x, y, w, h], first.__send__(:native))
        elsif second.is_a?(Texture)
          ArgumentCount.none_after(6, no_third)
          Native::Graphics.new_quad_of_texture(first, [x, y, w, h], second.__send__(:native))
        elsif third.nil?
          raise ArgumentError, "wrong number of arguments (given 5, expected 6..7)" if second.nil?

          Native::Graphics.new_quad(1, [x, y, w, h], first, second)
        else
          raise TypeError, "wrong argument type nil (expected Float)" if second.nil?

          Native::Graphics.new_quad(first, [x, y, w, h], second, third)
        end
        from_native(native)
      end

      def viewport
        @native.viewport
      end

      def viewport=(viewport)
        values = Array(viewport)
        # w_Quad_setViewport reads the texture's size only where
        # lua_isnoneornil finds one (wrap_Quad.cpp:44).
        values = values.first(4) if values.size > 4 && values.drop(4).all?(&:nil?)
        unless values.size == 4 || values.size == 6
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 4 or 6)"
        end

        @native.set_viewport(values.fetch(0), values.fetch(1), values.fetch(2), values.fetch(3), values[4], values[5])
      end

      def texture_dimensions
        @native.texture_dimensions
      end

      def layer
        @native.layer
      end

      def layer=(layer)
        @native.set_layer(layer)
      end
    end
  end
end
