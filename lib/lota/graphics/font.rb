# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Font < Object
      # Its +new+, the constructor love.graphics.newFont becomes
      # (rule 2 of doc/contributors/design/translation.md), which Lota::Object
      # leaves private.
      public_class_method :new

      # Wraps a Font the engine made, such as the default font
      # Lota::Graphics.font returns.
      private_class_method def self.from_native(native)
        font = allocate
        font.instance_variable_set(:@native, native)
        font
      end

      def initialize(*arguments, hinting: nil, dpiscale: nil, sdf: false)
        first = arguments.first
        if first.is_a?(Lota::Font::Rasterizer)
          ArgumentCount.check(arguments.size, 1)
          @native = Native::Graphics.new_font_of_rasterizer(first.native)
          return
        end

        # LÖVE takes its default font only when nothing is given (lua_isnone,
        # src/modules/font/wrap_Font.cpp:40).
        raise TypeError, "wrong argument type NilClass (expected filename, File, or FileData)" if first.nil? && !arguments.empty?

        data = first unless first.is_a?(Numeric)
        if data && !arguments[1].nil? && !arguments[1].is_a?(Numeric)
          initialize_bmfont(data, arguments.drop(1), !hinting.nil? || !dpiscale.nil? || sdf)
          return
        end

        ArgumentCount.check(arguments.size, data ? 1..4 : 0..3)
        size, legacy_hinting, legacy_dpiscale = data ? arguments.drop(1) : arguments #: [argument?, argument?, number_or_text?]
        # w_newTrueTypeRasterizer reads the settings after the size only when
        # the first of them is given (src/modules/font/wrap_Font.cpp:118-119
        # and 127-128), and ignores a DPI scale after a nil hinting.
        if legacy_hinting.nil?
          ArgumentCount.none_after(arguments.size - 1, legacy_dpiscale.nil?)
        else
          if hinting || dpiscale
            raise ArgumentError, "give the hinting and DPI scale after the size or as keywords, not both"
          end

          hinting = legacy_hinting
          dpiscale = legacy_dpiscale
        end
        @native = native_font(data, size, hinting, dpiscale, sdf)
      end

      # w_newBMFontRasterizer's font (src/modules/font/wrap_Font.cpp,
      # lines 158-196): the definition in +data+ with its +images+ and
      # DPI scale.
      private def initialize_bmfont(data, rest, settings)
        images, given_dpiscale, *more = rest
        dpiscale = given_dpiscale #: number_or_text?
        raise ArgumentError, "a BMFont takes no hinting, dpiscale:, or sdf: settings" if settings
        raise ArgumentError, "wrong number of arguments (given #{more.size + 3}, expected 2..3)" unless more.empty?

        definition = Filesystem.__send__(:native_file_data, data)
        pages = (images.is_a?(Array) ? images : [images]).map { |image| Lota::Font.__send__(:image_data, image) }
        @native = Native::Graphics.new_bmfont(definition, pages, dpiscale)
      end

      # The engine's Font, made as w_newRasterizer chooses: LÖVE's default
      # font without data, the font in +data+ at LÖVE's default size
      # without a size, and a TrueType font otherwise. A file name or a
      # File is read as luax_getfiledata reads it (wrap_Filesystem.cpp:
      # 308-379), and a TrueType font takes any Data as it is
      # (wrap_Font.cpp:131-138). Given a size, it reads the size, then the
      # settings, then the font, as w_newTrueTypeRasterizer does
      # (wrap_Font.cpp:124-138).
      private def native_font(data, size, hinting, dpiscale, sdf)
        size = Lua.opt_integer(size)
        if data.nil?
          hinting, dpiscale = truetype_settings(hinting, dpiscale)
          return Native::Graphics.new_default_font(size, hinting, dpiscale, sdf)
        end
        if size.nil?
          Lota::Font::TrueTypeRasterizer.__send__(:need_size, [], hinting, dpiscale, sdf)
          return Native::Graphics.new_font_from_file(Filesystem.__send__(:native_file_data, data))
        end

        hinting, dpiscale = truetype_settings(hinting, dpiscale)
        native = data.is_a?(Lota::Data) ? data.__send__(:native) : Filesystem.__send__(:native_file_data, data)
        Native::Graphics.new_truetype_font(native, size, hinting, dpiscale, sdf)
      end

      # The hinting mode's name and the DPI scale, read as
      # luax_checktruetypesettings reads them (wrap_Font.cpp:67-104): the
      # hinting mode first, which raises at once when LÖVE does not know
      # it, then the DPI scale.
      private def truetype_settings(hinting, dpiscale)
        name = case hinting
        when Symbol, String then hinting.to_s.tap { |mode| Native::Font.check_truetype_hinting(mode) }
        when nil then nil
        else raise TypeError, "wrong argument type #{hinting.class} for hinting (expected Symbol)"
        end
        [name, dpiscale]
      end

      def height
        @native.height
      end

      def width(text)
        case text
        when String then @native.text_width(text)
        when Integer, Float then @native.glyph_width(text)
        else raise TypeError, "wrong argument type #{text.class} (expected String or Integer)"
        end
      end

      def wrap(text, wraplimit)
        @native.wrap(Graphics.__send__(:colored_text, text, "Lota::Graphics::Font#wrap"), wraplimit)
      end

      def line_height=(height)
        @native.set_line_height(height)
      end

      def line_height
        @native.line_height
      end

      def filter=(filter)
        min, mag, anisotropy = ArgumentCount.written(filter, 1..3)
        anisotropy = Lua.opt_number(anisotropy, 1)
        @native.set_filter(EnumName.of(min), mag && EnumName.of(mag), anisotropy)
      end

      def filter
        min, mag, anisotropy = @native.filter
        [min.to_sym, mag.to_sym, anisotropy]
      end

      def ascent
        @native.ascent
      end

      def descent
        @native.descent
      end

      def baseline
        @native.baseline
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

      def kerning(left, right)
        left.is_a?(String) ? @native.text_kerning(left, right) : @native.glyph_kerning(left, right)
      end

      def fallbacks=(fonts)
        natives = Array(fonts).map do |font|
          raise TypeError, "wrong argument type #{font.class} (expected Lota::Graphics::Font)" unless font.is_a?(Font)

          font.native
        end
        @native.set_fallbacks(natives)
      end

      def dpi_scale
        @native.dpi_scale
      end
    end
  end
end
