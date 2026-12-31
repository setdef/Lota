# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Font
    module ImageRasterizer
      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      #--
      def self.new(image, glyphs, extraspacing = nil, dpiscale = nil)
        data = Font.__send__(:image_data, image)
        raise TypeError, "wrong argument type #{glyphs.class} for glyphs (expected String)" unless Lua.text?(glyphs)

        extraspacing = Lua.opt_integer(extraspacing)
        Rasterizer.__send__(:from_native, Native::Font.new_image_rasterizer(data, glyphs, extraspacing, dpiscale))
      end

      # SPDX-SnippetEnd

      #--
      def self.===(object)
        object.is_a?(Rasterizer) && object.__send__(:native).image?
      end
    end
  end
end
