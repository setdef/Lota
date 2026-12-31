# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Font
    class Rasterizer < Object
      # Its +new+, the constructor love.font.newRasterizer becomes
      # (rule 2 of doc/contributors/design/translation.md), which Lota::Object
      # leaves private.
      public_class_method :new

      # Wraps a Rasterizer the engine made.
      private_class_method def self.from_native(native)
        rasterizer = allocate
        rasterizer.instance_variable_set(:@native, native)
        rasterizer
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      #--
      def initialize(*arguments, hinting: nil, dpiscale: nil, sdf: false)
        first, second = arguments
        @native = if arguments.empty? || first.is_a?(Numeric) || second.is_a?(Numeric)
          TrueTypeRasterizer.__send__(:native, arguments, hinting, dpiscale, sdf)
        elsif second.nil?
          TrueTypeRasterizer.__send__(:need_size, arguments.drop(2), hinting, dpiscale, sdf)
          Native::Font.new_rasterizer(Filesystem.__send__(:native_file_data, first))
        else
          BMFontRasterizer.__send__(:native, arguments, !hinting.nil? || !dpiscale.nil? || sdf)
        end
      end

      # SPDX-SnippetEnd

      #--
      def height
        @native.height
      end

      def advance
        @native.advance
      end

      def ascent
        @native.ascent
      end

      def descent
        @native.descent
      end

      def line_height
        @native.line_height
      end

      def glyph_data(glyph)
        glyph_native = case glyph
        when String then @native.glyph_data_of_text(glyph)
        when Integer, Float then @native.glyph_data(glyph)
        else raise TypeError, "wrong argument type #{glyph.class} (expected String or Integer)"
        end
        GlyphData.__send__(:from_native, glyph_native)
      end

      def glyph_count
        @native.glyph_count
      end

      def glyphs?(*glyphs)
        raise ArgumentError, "wrong number of arguments (given 0, expected 1+)" if glyphs.empty?

        glyphs.all? do |glyph|
          case glyph
          when String then @native.text_glyphs?(glyph)
          when Integer, Float then @native.glyph?(glyph)
          else raise TypeError, "wrong argument type #{glyph.class} (expected String or Integer)"
          end
        end
      end
    end
  end
end
