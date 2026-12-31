# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module ImageFont
      def self.new(image, glyphs = (alone = true) && nil, extraspacing = nil, dpiscale = nil)
        if image.is_a?(Lota::Font::Rasterizer)
          ArgumentCount.none_after(1, alone)
          return Font.__send__(:from_native, Native::Graphics.new_font_of_rasterizer(image.__send__(:native)))
        end

        # luaL_checktype, which takes no number for the text, unlike
        # Lota::Font::ImageRasterizer.new's luaL_checkstring.
        raise TypeError, "wrong argument type #{glyphs.class} (expected String)" unless glyphs.is_a?(String)

        data = Lota::Font.__send__(:image_data, image)
        Font.__send__(:from_native, Native::Graphics.new_image_font(data, glyphs, extraspacing, dpiscale))
      end

      def self.===(object)
        object.is_a?(Font)
      end
    end
  end
end
