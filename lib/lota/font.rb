# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Font
    # The ImageData of +image+, which LÖVE converts as convimagedata does
    # (src/modules/font/wrap_Font.cpp:152-156), through
    # love.image.newImageData: a file name, a Lota::Filesystem::File, or a
    # Lota::Filesystem::FileData is decoded, and an ImageData is used as
    # it is.
    private_class_method def self.image_data(image)
      case image
      when Image::ImageData then image.__send__(:native)
      when String, Filesystem::File, Filesystem::FileData then Image::ImageData.new(image).__send__(:native)
      else raise TypeError, "wrong argument type #{image.class} (expected Lota::Image::ImageData)"
      end
    end
  end
end

require_relative "font/rasterizer"
require_relative "font/glyph_data"
require_relative "font/true_type_rasterizer"
require_relative "font/bm_font_rasterizer"
require_relative "font/image_rasterizer"
