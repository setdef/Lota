# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "image/image_data"
require_relative "image/compressed_image_data"
require_relative "image/compressed_data"

module Lota
  module Image
    def self.compressed?(file)
      Native::Image.compressed?(Filesystem.__send__(:native_data, file))
    end

    def self.new_cube_faces(image_data)
      unless image_data.is_a?(ImageData)
        raise TypeError, "wrong argument type #{image_data.class} (expected Lota::Image::ImageData)"
      end

      Native::Image.new_cube_faces(image_data.__send__(:native)).map { |native| ImageData.__send__(:from_native, native) }
    end
  end
end
