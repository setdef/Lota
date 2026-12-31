# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Font
    class GlyphData < Data
      # Its +new+, the constructor love.font.newGlyphData becomes
      # (rule 2 of doc/contributors/design/translation.md), which Lota::Object
      # leaves private.
      public_class_method :new

      # Wraps a GlyphData the engine made.
      private_class_method def self.from_native(native)
        glyph_data = allocate
        glyph_data.instance_variable_set(:@native, native)
        glyph_data.freeze
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      #--
      def initialize(rasterizer, glyph)
        unless rasterizer.is_a?(Rasterizer)
          raise TypeError, "wrong argument type #{rasterizer.class} (expected Lota::Font::Rasterizer)"
        end

        @native = case glyph
        when String then Native::Font.new_glyph_data_of_text(rasterizer.native, glyph)
        when Integer, Float then Native::Font.new_glyph_data(rasterizer.native, glyph)
        else raise TypeError, "wrong argument type #{glyph.class} (expected String or Integer)"
        end
        freeze
      end

      # SPDX-SnippetEnd

      #--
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
        @native.dimensions
      end

      def glyph
        @native.glyph
      end

      def glyph_string
        @native.glyph_string
      end

      def advance
        @native.advance
      end

      def bearing
        @native.bearing
      end

      def bounding_box
        @native.bounding_box
      end

      def format
        @native.format.to_sym
      end
    end
  end
end
