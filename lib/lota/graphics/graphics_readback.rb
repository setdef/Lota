# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class GraphicsReadback < Object
      # Wraps a GraphicsReadback the engine made.
      private_class_method def self.from_native(native)
        readback = allocate
        readback.instance_variable_set(:@native, native)
        readback
      end

      def complete?
        @native.complete?
      end

      def error?
        @native.error?
      end

      def wait
        @native.wait
      end

      def update
        @native.update
      end

      def buffer_data
        native = @native.buffer_data
        native && Lota::Data::ByteData.__send__(:from_native, native)
      end

      def image_data
        native = @native.image_data
        native && Lota::Image::ImageData.__send__(:from_native, native)
      end
    end
  end
end
