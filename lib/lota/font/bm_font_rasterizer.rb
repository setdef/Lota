# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Font
    module BMFontRasterizer
      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      #--
      def self.new(definition, images = nil, dpiscale = nil)
        Rasterizer.__send__(:from_native, native([definition, images, dpiscale], false))
      end

      # The engine's Rasterizer for +arguments+, the definition, images, and
      # DPI scale. A BMFont has no TrueType settings, so given +settings+,
      # as Lota::Font::Rasterizer.new may be, it raises ArgumentError.
      private_class_method def self.native(arguments, settings)
        raise ArgumentError, "a BMFont takes no hinting, dpiscale:, or sdf: settings" if settings
        raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 1..3)" if arguments.size > 3

        definition, images, dpiscale = arguments #: [file, ::Object?, number_or_text?]
        data = Filesystem.__send__(:native_file_data, definition)
        pages = images.is_a?(Array) ? images : [images].compact
        Native::Font.new_bmfont_rasterizer(data, pages.map { |image| Font.__send__(:image_data, image) }, dpiscale)
      end

      # SPDX-SnippetEnd

      #--
      def self.===(object)
        object.is_a?(Rasterizer) && object.__send__(:native).bmfont?
      end
    end
  end
end
