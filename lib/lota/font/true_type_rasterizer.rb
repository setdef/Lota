# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Font
    module TrueTypeRasterizer
      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      #--
      def self.new(*arguments, hinting: nil, dpiscale: nil, sdf: false)
        Rasterizer.__send__(:from_native, native(arguments, hinting, dpiscale, sdf))
      end

      # The engine's Rasterizer for +arguments+ and the settings, made as
      # w_newTrueTypeRasterizer chooses: LÖVE's default font when the
      # first is a number or there is none, and the font in the first
      # otherwise.
      private_class_method def self.native(arguments, hinting, dpiscale, sdf)
        source = arguments.first unless arguments.first.is_a?(Numeric)
        raise TypeError, "wrong argument type NilClass (expected filename, File, or FileData)" if source.nil? && !arguments.empty? && !arguments.first.is_a?(Numeric)

        rest = source.nil? ? arguments : arguments.drop(1)
        size, *legacy = rest
        if legacy.size > 2
          raise ArgumentError,
            "wrong number of arguments (given #{arguments.size}, expected #{source.nil? ? '0..3' : '1..4'})"
        end

        size = Lua.opt_integer(size)
        hinting, dpiscale = settings(legacy, hinting, dpiscale, sdf)
        return Native::Font.new_default_truetype_rasterizer(size, hinting, dpiscale, sdf) if source.nil?

        data = source.is_a?(Data) ? source.__send__(:native) : Filesystem.__send__(:native_file_data, source)
        Native::Font.new_truetype_rasterizer(data, size, hinting, dpiscale, sdf)
      end

      # Raises ArgumentError when a font file with no size has settings, the
      # arguments +after+ the size or the keywords, which LÖVE ignores then
      # (w_newRasterizer, src/modules/font/wrap_Font.cpp:42-61).
      private_class_method def self.need_size(after, hinting, dpiscale, sdf)
        return if after.empty? && hinting.nil? && dpiscale.nil? && !sdf

        raise ArgumentError, "give the size of a font file's glyphs before its hinting, DPI scale, or sdf:"
      end

      # The hinting mode's name and the DPI scale, from the hinting mode
      # and DPI scale +legacy+ holds after the size, or else from the
      # keywords, as luax_checktruetypesettings reads a string or a table
      # (src/modules/font/wrap_Font.cpp:67-104).
      private_class_method def self.settings(legacy, hinting, dpiscale, sdf)
        legacy_hinting, legacy_dpiscale = legacy #: [::Object?, number_or_text?]
        case legacy_hinting
        when nil
          ArgumentCount.none_after(legacy.size, legacy_dpiscale.nil?)
          [name_of(hinting), dpiscale]
        when Symbol, String
          unless hinting.nil? && dpiscale.nil? && !sdf
            raise ArgumentError, "give the hinting and DPI scale after the size or as keywords, not both"
          end

          [name_of(legacy_hinting), legacy_dpiscale]
        else raise TypeError, "wrong argument type #{legacy_hinting.class} for hinting (expected Symbol)"
        end
      end

      # The hinting mode's name, or +nil+ for LÖVE's default. An unknown
      # mode raises here, as luax_checktruetypesettings raises before it
      # reads the DPI scale (src/modules/font/wrap_Font.cpp:73-78 and
      # 85-96), and so before the font is read.
      private_class_method def self.name_of(hinting)
        name = case hinting
        when Symbol, String then EnumName.of(hinting)
        when nil then return nil
        else raise TypeError, "wrong argument type #{hinting.class} for hinting (expected Symbol)"
        end
        Native::Font.check_truetype_hinting(name)
        name
      end

      # SPDX-SnippetEnd

      #--
      def self.===(object)
        object.is_a?(Rasterizer) && object.__send__(:native).truetype?
      end
    end
  end
end
