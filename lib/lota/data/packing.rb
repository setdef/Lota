# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig/sizeof"

module Lota
  class Data
    # Lua 5.3's string.pack, string.unpack, and string.packsize, which
    # love.data.pack, unpack, and getPackedSize call in the copy LÖVE
    # bundles (src/libraries/lua53/lstrlib.c:155-599), ported to Ruby,
    # since Lota builds no Lua (doc/contributors/design/engine.md).
    #
    # The sizes are those of the machine's C types, as LÖVE's build
    # compiles them: a long is 4 bytes on Windows and 8 elsewhere, and a
    # lua_Integer is LuaJIT's, a ptrdiff_t of 8 bytes. A luaL_argerror
    # raises ArgumentError with its message, and a luaL_error
    # RuntimeError, as Lota raises for the same errors from LÖVE's C++.
    module Packing
      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 1994-2014 Lua.org, PUC-Rio
      # SPDX-SnippetCopyrightText: 2015 Kepler Project
      # SPDX-License-Identifier: MIT
      #
      # Ported from vendor/love/src/libraries/lua53/lstrlib.c, as cited
      # below, which the LOVE Development Team modified to work with Lua
      # 5.1's API.

      # MAXINTSIZE, the most bytes of an integer (line 180).
      MAXINTSIZE = 16
      # SZINT, the bytes of a lua_Integer (line 189).
      SZINT = RbConfig::SIZEOF.fetch("ptrdiff_t")
      # MAXALIGN, the alignment of the widest of a double, a pointer, and
      # a lua_Integer (lines 200-205), where a double is the widest.
      MAXALIGN = RbConfig::SIZEOF.fetch("double")
      # A size_t's bytes.
      SIZE_T = RbConfig::SIZEOF.fetch("size_t")
      # MAXSIZE, a size that fits in an int (lines 155-156).
      MAXSIZE = (2 ** 31) - 1
      # The options of a fixed size and kind (getoption, lines 290-325).
      FIXED = {
        "b" => [:int, 1],
        "B" => [:uint, 1],
        "h" => [:int, RbConfig::SIZEOF.fetch("short")],
        "H" => [:uint, RbConfig::SIZEOF.fetch("short")],
        "l" => [:int, RbConfig::SIZEOF.fetch("long")],
        "L" => [:uint, RbConfig::SIZEOF.fetch("long")],
        "j" => [:int, SZINT],
        "J" => [:uint, SZINT],
        "T" => [:uint, SIZE_T],
        "f" => [:float, 4],
        "d" => [:float, 8],
        "n" => [:float, 8],
        "x" => [:padding, 1],
        "z" => [:zstr, 0],
        "X" => [:paddalign, 0],
      }.freeze
      # Every bit of a lua_Unsigned, and the range of a lua_Integer.
      UNSIGNED = (2 ** (8 * SZINT)) - 1
      SIGNED = (-(2 ** ((8 * SZINT) - 1))..((2 ** ((8 * SZINT) - 1)) - 1))

      # An option that packs nothing, as getoption's Knop.
      # pym permit next-line NullLiteral: pack and unpack skip any option they don't know, so no value here changes what they do
      NOP = [nil, 0].freeze

      # A format string being read, with the byte order and alignment its
      # options set (Header, lines 222-226).
      class Format
        attr_reader :little

        def initialize(format)
          @format = format
          @index = 0
          # Every processor Lota builds for is little-endian.
          @little = true
          @maxalign = 1
        end

        # Whether every option has been read.
        def done?
          @index >= @format.bytesize
        end

        # getdetails (lines 337-355): the next option, its size, and the
        # padding before it that aligns it at +totalsize+.
        def details(totalsize)
          option, size = self.option
          align = size
          if option == :paddalign && (done? || (next_option = self.option).first == :char || (align = next_option.last).zero?)
            raise ArgumentError, "invalid next option for option 'X'"
          end
          return [option, size, 0] if align.zero? || option == :char

          align = [align, @maxalign].min
          raise ArgumentError, "format asks for alignment not power of 2" unless align.nobits?(align - 1)

          [option, size, (align - (totalsize & (align - 1))) & (align - 1)]
        end

        # getoption (lines 290-325): the next option and its size, or
        # nil for one that only sets the byte order or the alignment.
        def option
          character = @format.byteslice(@index)
          @index += 1
          return FIXED.fetch(character) if FIXED.key?(character)

          case character
          when "i" then [:int, limited(4)]
          when "I" then [:uint, limited(4)]
          when "s" then [:string, limited(SIZE_T)]
          when "c" then [:char, number(-1).tap { |size| raise "missing size for format option 'c'" if size == -1 }]
          when " " then NOP
          when "<", "=" then setting { @little = true }
          when ">" then setting { @little = false }
          when "!" then setting { @maxalign = limited(MAXALIGN) }
          else raise "invalid format option '#{character}'"
          end
        end

        private def setting
          yield
          NOP
        end

        # getnum (lines 251-261): the numeral at the reading position, or
        # +default+ when there is none.
        private def number(default)
          return default unless digit?

          value = 0
          loop do
            value = (value * 10) + @format.getbyte(@index) - 48
            @index += 1
            break unless digit? && value <= (MAXSIZE - 9) / 10
          end
          value
        end

        private def digit?
          byte = @format.getbyte(@index)
          !byte.nil? && byte.between?(48, 57)
        end

        # getnumlimit (lines 268-274).
        private def limited(default)
          size = number(default)
          raise "integral size (#{size}) out of limits [1,#{MAXINTSIZE}]" if size > MAXINTSIZE || size <= 0

          size
        end
      end

      # lua53_str_pack (lines 399-479): +values+ packed by +format+, as a
      # binary String.
      def self.pack(format, values, before = 0)
        reader = Format.new(string(format))
        packed = "".b
        totalsize = 0
        arg = -1
        until reader.done?
          option, size, ntoalign = reader.details(totalsize)
          totalsize += ntoalign + size
          packed << ("\0" * ntoalign)
          arg += 1
          case option
          when :int then pack_int(packed, values[arg], size, reader.little)
          when :uint then pack_uint(packed, values[arg], size, reader.little)
          when :float then packed << [float(values[arg])].pack(float_directive(size, reader.little))
          when :char
            bytes = string(values[arg]).b
            raise ArgumentError, "string longer than given size" unless bytes.bytesize <= size

            packed << bytes << ("\0" * (size - bytes.bytesize))
          when :string
            bytes = string(values[arg]).b
            unless bytes.bytesize < (1 << (size * 8))
              raise ArgumentError, "string length does not fit in given size"
            end

            packint(packed, bytes.bytesize, reader.little, size)
            packed << bytes
            totalsize += bytes.bytesize
          when :zstr
            bytes = string(values[arg]).b
            raise ArgumentError, "string contains zeros" if bytes.include?("\0")

            packed << bytes << "\0"
            totalsize += bytes.bytesize + 1
          when :padding
            packed << "\0"
            arg -= 1
          else arg -= 1
          end
        end
        ArgumentCount.check(before + values.size, before + arg + 1)
        packed
      end

      # lua53_str_packsize (lines 482-504): how many bytes +format+ packs,
      # which may not hold a string of a length of its own.
      def self.packed_size(format)
        reader = Format.new(string(format))
        totalsize = 0
        until reader.done?
          option, size, ntoalign = reader.details(totalsize)
          size += ntoalign
          raise ArgumentError, "format result too large" unless totalsize <= MAXSIZE - size

          totalsize += size
          raise ArgumentError, "variable-length format" if %i[string zstr].include?(option)
        end
        totalsize
      end

      # lua53_str_unpack (lines 541-599): the values +format+ packed in
      # +data+, a binary String, from byte +position+, counted from 1 and
      # back from the end when negative, then the position after them.
      def self.unpack(format, data, position)
        reader = Format.new(string(format))
        length = data.bytesize
        pos = relative(position.nil? ? 1 : integer(position), length) - 1
        raise ArgumentError, "initial position out of string" unless pos.between?(0, length)

        results = [] #: Array[Integer | Float | String]
        until reader.done?
          option, size, ntoalign = reader.details(pos)
          raise ArgumentError, "data string too short" if pos + ntoalign + size > length

          pos += ntoalign
          case option
          when :int, :uint then results << unpackint(data, pos, reader.little, size, option == :int)
          when :float
            number = data.byteslice(pos, size).to_s.unpack1(float_directive(size, reader.little)) #: Float
            results << number
          when :char then results << data.byteslice(pos, size).to_s
          when :string
            len = unpackint(data, pos, reader.little, size, false) & UNSIGNED
            raise ArgumentError, "data string too short" unless pos + len + size <= length

            results << data.byteslice(pos + size, len).to_s
            pos += len
          when :zstr
            len = (data.index("\0", pos) || length) - pos
            results << data.byteslice(pos, len).to_s
            pos += len + 1
          end
          pos += size
        end
        results << (pos + 1)
      end

      # posrelat (lines 160-164): a position counted back from the end
      # when negative.
      private_class_method def self.relative(pos, length)
        pos.negative? ? length + pos + 1 : pos
      end

      # Kint (lines 414-422): a signed integer, which must fit in +size+
      # bytes.
      private_class_method def self.pack_int(packed, value, size, little)
        n = integer(value)
        lim = 1 << ((size * 8) - 1)
        raise ArgumentError, "integer overflow" unless (-lim...lim).cover?(n)

        packint(packed, n, little, size)
      end

      # Kuint (lines 423-429): an unsigned integer, which must fit in
      # +size+ bytes, as the lua_Unsigned a negative one becomes does not.
      private_class_method def self.pack_uint(packed, value, size, little)
        n = integer(value)
        raise ArgumentError, "unsigned overflow" unless size >= SZINT || (0...(1 << (size * 8))).cover?(n)

        packint(packed, n & UNSIGNED, little, size)
      end

      # packint (lines 364-378): a negative +n+ is extended with its sign,
      # as Ruby's Integer#>> extends it.
      private_class_method def self.packint(packed, n, little, size)
        bytes = Array.new(size) { |i| (n >> (8 * i)) & 0xFF }
        bytes.reverse! unless little
        packed << bytes.pack("C*")
      end

      # unpackint (lines 515-538): the lua_Integer of +size+ bytes from
      # +at+, which more bytes than it has must not overflow.
      private_class_method def self.unpackint(data, at, little, size, signed)
        bytes = data.byteslice(at, size).to_s.bytes
        bytes.reverse! if little
        value = bytes.reduce(0) { |sum, byte| (sum << 8) | byte }
        value -= 1 << (8 * size) if signed && value[(8 * size) - 1] == 1
        unless (signed ? SIGNED : 0..UNSIGNED).cover?(value)
          raise "#{size}-byte integer does not fit into Lua Integer"
        end

        (value > SIGNED.end) ? value - UNSIGNED - 1 : value
      end

      # The pack directive of a float of +size+ bytes in the byte order.
      private_class_method def self.float_directive(size, little)
        (size == 4) ? (little ? "e" : "g") : (little ? "E" : "G")
      end

      # luaL_checkinteger: a number, truncated toward zero as LuaJIT's
      # lua_tointeger truncates a double. A double past a lua_Integer is
      # its nearest end, as LuaJIT converts it on ARM, so that it fits no
      # smaller integer, as on x86 too.
      private_class_method def self.integer(value)
        Lua.check_integer(value).clamp(SIGNED)
      end

      # luaL_checknumber.
      private_class_method def self.float(value)
        Lua.check_number(value).to_f
      end

      # luaL_checklstring.
      private_class_method def self.string(value)
        Lua.check_text(value)
      end

      # SPDX-SnippetEnd
    end
    private_constant :Packing
  end
end
