# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Mouse
    class Cursor < Object
      # Wraps a Cursor the engine made.
      private_class_method def self.from_native(native)
        cursor = allocate
        cursor.instance_variable_set(:@native, native)
        cursor
      end

      def self.new(image, hotx = 0, hoty = 0)
        images = (image.is_a?(Array) ? image : [image]).map do |each|
          (each.is_a?(Image::ImageData) ? each : Image::ImageData.new(each)).__send__(:native)
        end
        from_native(Native::Mouse.new_cursor(images, hotx.nil? ? 0 : hotx, hoty.nil? ? 0 : hoty))
      end

      def get_type
        @native.get_type.to_sym
      end
    end
  end
end
