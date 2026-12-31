# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Image
    class ImageData < Data
      # Its +new+, the constructor love.image.newImageData becomes
      # (rule 2 of doc/contributors/design/translation.md), which Lota::Object
      # leaves private.
      public_class_method :new

      # Wraps an ImageData the engine made, such as one read back from a
      # canvas.
      private_class_method def self.from_native(native)
        image_data = allocate
        image_data.instance_variable_set(:@native, native)
        image_data.freeze
      end

      def initialize(source, height = (alone = true) && nil, format = nil, rawdata = nil)
        @native = if Lua.number?(source)
          bytes = case rawdata
          when Data then data_bytes(rawdata)
          else rawdata
          end
          Native::Image.new_sized_image_data(Lua.check_integer(source), Lua.check_integer(height), format && EnumName.of(format), bytes)
        else
          ArgumentCount.none_after(1, alone)
          Native::Image.new_image_data(Filesystem.__send__(:native_data, source))
        end
        freeze
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end

      def width
        @native.width
      end

      def height
        @native.height
      end

      def dimensions
        [@native.width, @native.height]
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

      def paste(source, dx, dy, sx = 0, sy = 0, sw = nil, sh = nil)
        raise TypeError, "wrong argument type #{source.class} (expected Lota::Image::ImageData)" unless source.is_a?(ImageData)

        @native.paste(source.native, dx, dy, sx, sy, sw, sh)
      end

      def encode(format, filename = nil)
        Filesystem::FileData.__send__(:from_native, @native.encode(EnumName.of(format), filename))
      end

      def pixel(x, y)
        @native.pixel(x, y)
      end

      def pixel=(arguments)
        ArgumentCount.check(arguments.size, arguments[2].is_a?(Array) ? 3 : 5..6)
        @native.set_pixel(arguments)
      end

      def map_pixel(x = nil, y = nil, width = nil, height = nil, &block)
        @native.map_pixel([block, x, y, width, height])
      end

      # The bytes of +data+, as a String: none for an empty Data, whose
      # string LÖVE would refuse, so that LÖVE's own message about the
      # size is the one raised.
      private def data_bytes(data)
        data.size.zero? ? "" : data.string
      end
    end
  end
end
