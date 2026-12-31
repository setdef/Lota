# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Image
    class CompressedImageData < Data
      # Wraps a CompressedImageData the engine made.
      private_class_method def self.from_native(native)
        data = allocate
        data.instance_variable_set(:@native, native)
        data.freeze
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end

      def width(mipmap = nil)
        @native.width(mipmap || 1)
      end

      def height(mipmap = nil)
        @native.height(mipmap || 1)
      end

      def dimensions(mipmap = nil)
        @native.dimensions(mipmap || 1)
      end

      def mipmap_count
        @native.mipmap_count
      end

      def format
        @native.format.to_sym
      end

      def linear=(linear)
        raise TypeError, "wrong argument type #{linear.class} (expected true or false)" unless [true, false].include?(linear)

        @native.set_linear(linear == true)
      end

      def linear?
        @native.linear?
      end
    end
  end
end
