# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/argument_count"
require "lota/lua"
require "lota/data/packing"

module Lota
  # What Lota::Data.pack, unpack, and packed_size give, which LÖVE gives by
  # Lua 5.3's string.pack (vendor/love/src/libraries/lua53/lstrlib.c).
  class DataPackingTest < Minitest::Test
    PACKING = Data.const_get(:Packing)

    # The bytes of a C long, 4 on Windows and 8 elsewhere.
    LONG = [0].pack("l!").bytesize

    SIZES = %w[b B h H l L j J T i I f d n x c3 i1 i16].zip([1, 1, 2, 2, LONG, LONG, 8, 8, 8, 4, 4, 4, 8, 8, 1, 3, 1, 16]).to_h.merge(" <>=" => 0).freeze

    def pack(format, *values) = PACKING.pack(format, values)
    def unpack(format, data, position = nil) = PACKING.unpack(format, data.b, position)
    def size(format) = PACKING.packed_size(format)

    def refusal(error = ArgumentError, &) = assert_raises(error, &).message

    def test_each_option_of_a_fixed_size_packs_that_many_bytes
      assert_equal SIZES, SIZES.to_h { |format, _| [format, size(format)] }
    end

    def test_each_integer_option_is_signed_or_not
      ones = "\xFF".b * 16
      signed = ["b", "h", "l", "j", "i", "i3"]
      unsigned = { "B" => 255, "H" => 65_535, "I" => 4_294_967_295, "I3" => 16_777_215 }

      signed.each { |format| assert_equal(-1, unpack(format, ones).first, format) }
      unsigned.each { |format, most| assert_equal most, unpack(format, ones).first, format }
      # An unsigned integer of 8 bytes is a lua_Integer, which is signed.
      assert_equal([-1, -1], [unpack("J", ones).first, unpack("T", ones).first])
      assert_equal((LONG == 4) ? 4_294_967_295 : -1, unpack("L", ones).first)
    end

    def test_an_integers_sign_is_its_highest_bit
      assert_equal(-8_388_608, unpack("<i3", "\0\0\x80").first)
      assert_equal 8_388_607, unpack("<i3", "\xFF\xFF\x7F").first
      assert_equal(-9_223_372_036_854_775_808, unpack("<j", "\0\0\0\0\0\0\0\x80").first)
      assert_equal 9_223_372_036_854_775_807, unpack(">j", "\x7F\xFF\xFF\xFF\xFF\xFF\xFF\xFF").first
    end

    def test_byte_order_is_set_until_it_is_set_again
      assert_equal "\x01\0\0\x01\x01\0".b, pack("<H>H=H", 1, 1, 1)
      assert_equal "\x02\x01".b, pack("H", 258)
      # "<" and "=" set the order back after ">".
      assert_equal "\x00\x01\x01\x00".b, pack(">H<H", 1, 1)
      assert_equal "\x00\x01\x01\x00".b, pack(">H=H", 1, 1)
      assert_equal [258, 258, 5], unpack("<H>H", "\x02\x01\x01\x02")
      assert_equal "\x04\x03\x02\x01".b, pack("<i4", 0x01020304)
      assert_equal "\x01\x02\x03\x04".b, pack(">i4", 0x01020304)
    end

    def test_floats_are_packed_in_their_size_and_byte_order
      { "<f" => "e", ">f" => "g", "<d" => "E", ">d" => "G", "<n" => "E", ">n" => "G", "f" => "e", "d" => "E" }.each do |format, directive|
        bytes = [1.5].pack(directive)

        assert_equal bytes, pack(format, 1.5), format
        assert_equal [1.5, bytes.bytesize + 1], unpack(format, bytes), format
      end
      assert_equal [2.0].pack("E"), pack("d", "2")
    end

    def test_an_integer_that_does_not_fit_is_refused
      limits = [["b", -128, 127], ["h", -32_768, 32_767], ["i3", -8_388_608, 8_388_607], ["i7", -(2 ** 55), (2 ** 55) - 1]]
      limits.each do |format, least, most|
        assert_equal [least, most], unpack(format * 2, pack(format * 2, least, most)).first(2), format
        assert_equal "integer overflow", refusal { pack(format, least - 1) }, format
        assert_equal "integer overflow", refusal { pack(format, most + 1) }, format
      end
      { "B" => 255, "H" => 65_535, "I7" => (2 ** 56) - 1 }.each do |format, most|
        assert_equal [most], unpack(format, pack(format, most)).first(1), format
        assert_equal "unsigned overflow", refusal { pack(format, most + 1) }, format
        assert_equal "unsigned overflow", refusal { pack(format, -1) }, format
        assert_equal [0], unpack(format, pack(format, 0)).first(1), format
      end
    end

    # LuaJIT's lua_tointeger gives an end of a lua_Integer for a double past
    # it, neither of which fits fewer bytes (asked of the LuaJIT of
    # love-apple-dependencies, on arm64).
    def test_a_number_past_a_lua_integer_does_not_fit_fewer_bytes
      [2.0 ** 64, -(2.0 ** 64), 2 ** 64].each do |number|
        assert_equal "unsigned overflow", refusal { pack("B", number) }, number.to_s
        assert_equal "integer overflow", refusal { pack("b", number) }, number.to_s
      end
      assert_equal "\xFF\xFF\xFF\xFF\xFF\xFF\xFF\x7F".b, pack("<j", 2.0 ** 64)
    end

    # A lua_Integer's 8 bytes hold any integer, and one of more bytes is
    # extended with its sign.
    def test_an_integer_of_eight_bytes_or_more_is_extended
      assert_equal "\xFF".b * 8, pack("j", -1)
      assert_equal "\xFF".b * 8, pack("J", -1)
      assert_equal "\xFE#{"\xFF" * 15}".b, pack("<i16", -2)
      assert_equal "#{"\xFF" * 15}\xFE".b, pack(">i16", -2)
      assert_equal "\x02#{"\0" * 15}".b, pack("<i16", 2)
      assert_equal "#{"\0" * 15}\x02".b, pack(">i16", 2)
      assert_equal "#{"\xFF" * 8}#{"\0" * 8}".b, pack("<I16", -1)
      assert_equal "#{"\0" * 8}#{"\xFF" * 8}".b, pack(">I16", -1)
    end

    def test_a_number_is_cut_toward_zero_for_an_integer
      assert_equal "\x01\xFF".b, pack("bb", 1.9, -1.9)
      assert_match(/number expected/, refusal(TypeError) { pack("b", nil) })
      assert_match(/number expected/, refusal(TypeError) { pack("d", "one") })
    end

    def test_an_integer_of_more_than_eight_bytes_is_read_when_a_lua_integer_holds_it
      { "<" => -> (low, high) { low + high }, ">" => -> (low, high) { high.reverse + low.reverse } }.each do |order, join|
        one = "\x01#{"\0" * 7}".b
        ones = "\xFF".b * 8
        top = "#{"\0" * 7}\x80".b
        [
          ["i9", one, "\0", 1],
          ["i9", ones, "\xFF", -1],
          ["i9", top, "\xFF", -(2 ** 63)],
          ["I9", ones, "\0", -1],
          ["I9", one, "\0", 1],
          ["i10", ones, "\xFF\xFF", -1],
].each do |format, low, high, value|
          assert_equal value, unpack(order + format, join.call(low, high.b)).first, "#{order}#{format}"
        end
        [
          ["i9", one, "\x01"],
          ["i9", one, "\xFF"],
          ["i9", ones, "\0"],
          ["I9", ones, "\xFF"],
          ["i10", one, "\0\x01"],
          ["i10", one, "\x01\0"],
].each do |format, low, high|
          message = refusal(RuntimeError) { unpack(order + format, join.call(low, high.b)) }

          assert_equal "#{format[1..]}-byte integer does not fit into Lua Integer", message
        end
      end
    end

    def test_zero_is_read_from_more_than_eight_bytes
      ["i9", "I9"].each { |format| assert_equal [0, 10], unpack(format, "\0" * 9), format }
    end

    def test_a_string_of_a_fixed_size_is_padded_with_zeros
      assert_equal "ab\0\0".b, pack("c4", "ab")
      assert_equal "ab".b, pack("c2", "ab")
      assert_equal "".b, pack("c0", "")
      assert_equal "12".b, pack("c2", 12)
      assert_equal ["ab", "c", 4], unpack("c2c1", "abc")
      assert_equal "string longer than given size", refusal { pack("c2", "abc") }
      assert_equal "missing size for format option 'c'", refusal(RuntimeError) { pack("c", "a") }
      assert_match(/expected String/, refusal(TypeError) { pack("c1", nil) })
    end

    def test_a_string_is_counted_by_its_bytes
      assert_equal "\x02é".b, pack("s1", "é")
      assert_equal "é\0".b, pack("z", "é")
      assert_equal "é\0".b, pack("c3", "é")
      assert_equal "string longer than given size", refusal { pack("c1", "é") }
    end

    def test_a_string_follows_its_length
      assert_equal "\x03abc".b, pack("s1", "abc")
      assert_equal "\0\x03abc".b, pack(">s2", "abc")
      assert_equal "\x03\0\0\0\0\0\0\0abc".b, pack("<s", "abc")
      assert_equal ["abc", "d", 7], unpack("s1s1", "\x03abc\x01d")
      assert_equal 256, pack("s1", "a" * 255).bytesize
      assert_equal 258, pack("<s2", "a" * 256).bytesize
      assert_equal "string length does not fit in given size", refusal { pack("s1", "a" * 256) }
      assert_equal "\x02#{"\0" * 8}ab".b, pack("<s9", "ab")
      assert_equal ["a" * 200, 202], unpack("s1", "\xC8#{'a' * 200}")
    end

    def test_a_string_ends_at_a_zero
      assert_equal "ab\0c\0".b, pack("zz", "ab", "c")
      assert_equal ["ab", "c", 6], unpack("zz", "ab\0c\0")
      assert_equal ["abc", 5], unpack("z", "abc")
      assert_equal ["", 5], unpack("z", "abc", 4)
      assert_equal "string contains zeros", refusal { pack("z", "a\0b") }
    end

    def test_a_number_is_packed_as_a_string_is
      assert_equal "7\0\x017".b, pack("zs1", 7, 7)
    end

    def test_without_an_alignment_nothing_is_padded
      assert_equal 5, size("bi4")
      assert_equal 9, size("bd")
    end

    def test_an_option_is_aligned_to_its_size_or_to_the_most_that_is_set
      {
"!bh" => 4,
"!bi4" => 8,
"!bbi4" => 8,
"!bbbbi4" => 8,
"!bbbbbi4" => 12,
"!bd" => 16,
"!bi16" => 24,
"!2bi4" => 6,
"!4bd" => 12,
"!16bi16" => 32,
"!bc4" => 5,
"!bx" => 2,
}.each do |format, expected|
        assert_equal expected, size(format), format
      end
      assert_equal "\x01\0\0\0\x02\0\0\0".b, pack("<!4 b i4", 1, 2)
      assert_equal [1, 2, 9], unpack("<!4 b i4", "\x01\0\0\0\x02\0\0\0")
    end

    # unpack aligns by the position in the data, wherever it starts.
    def test_unpack_aligns_by_the_position_in_the_data
      assert_equal [2, 9], unpack("<!4 i4", "xxxx\x02\0\0\0", 2)
    end

    # A string's bytes count toward where the next option is aligned.
    def test_what_follows_a_string_is_aligned_after_it
      assert_equal "\x02ab\0\x01\0\0\0".b, pack("<!4 s1 i4", "ab", 1)
      assert_equal "a\0\0\0\x01\0\0\0".b, pack("<!4 z i4", "a", 1)
      assert_equal "abc\0\x01\0\0\0".b, pack("<!4 z i4", "abc", 1)
      # The lengths are such that subtracting one would pad another way.
      assert_equal "\x02ab#{"\0" * 5}\x01#{"\0" * 7}".b, pack("<!8 s1 i8", "ab", 1)
      assert_equal "ab\0#{"\0" * 5}\x01#{"\0" * 7}".b, pack("<!8 z i8", "ab", 1)
      assert_equal ["ab", 1, 9], unpack("<!4 s1 i4", "\x02ab\0\x01\0\0\0")
      assert_equal ["a", 1, 9], unpack("<!4 z i4", "a\0\0\0\x01\0\0\0")
    end

    def test_an_alignment_that_is_not_a_power_of_two_is_refused
      ["!3i4", "!i3", "!9i16"].each do |format|
        assert_equal "format asks for alignment not power of 2", refusal { size(format) }, format
      end
      assert_equal 3, size("!3b b b"), "an option of one byte needs none"
    end

    def test_x_pads_to_the_alignment_of_the_option_after_it
      { "!bXi8b" => 9, "!bXhb" => 3, "!bXsb" => 9, "!4bXdb" => 5, "!bXxb" => 2, "!bXbb" => 2, "bXi4b" => 2 }.each do |format, expected|
        assert_equal expected, size(format), format
      end
      assert_equal "\x01\0\0\0\x02".b, pack("<!4 b Xi4 b", 1, 2)
      assert_equal [1, 2, 6], unpack("<!4 b Xi4 b", "\x01\0\0\0\x02")
    end

    def test_x_without_an_option_to_align_by_is_refused
      ["X", "Xc4", "Xz", "XXi4", "X i4", "X<i4", "Xc0"].each do |format|
        assert_equal "invalid next option for option 'X'", refusal { size(format) }, format
      end
    end

    def test_a_size_past_its_limits_is_refused
      { "i17" => 17, "i0" => 0, "I17" => 17, "s0" => 0, "!17" => 17, "!0" => 0 }.each do |format, number|
        assert_equal "integral size (#{number}) out of limits [1,16]", refusal(RuntimeError) { size(format) }, format
      end
    end

    # getnum stops reading a numeral before it would pass MAXSIZE, so the
    # digit left over is read as an option (lstrlib.c:251-261).
    def test_a_numeral_is_read_as_far_as_an_int_holds_it
      assert_equal 2_147_483_630, size("c2147483630")
      assert_equal 2_147_483_639, size("c2147483639")
      assert_equal "invalid format option '0'", refusal(RuntimeError) { size("c2147483640") }
    end

    def test_a_size_past_an_int_is_refused
      assert_equal 2_147_483_647, size("c2147483639c8")
      assert_equal "format result too large", refusal { size("c2147483639c9") }
      assert_equal "format result too large", refusal { size("!c2147483639i8") }
    end

    def test_an_unknown_option_is_refused
      assert_equal "invalid format option 'q'", refusal(RuntimeError) { size("bq") }
    end

    def test_a_format_may_be_a_number_and_must_be_text
      assert_equal "invalid format option '1'", refusal(RuntimeError) { size(1) }
      [-> { size(nil) }, -> { pack(nil) }, -> { unpack(nil, "") }].each do |call|
        assert_match(/expected String/, refusal(TypeError, &call))
      end
    end

    def test_a_length_of_its_own_has_no_packed_size
      ["z", "s1", "bz"].each { |format| assert_equal "variable-length format", refusal { size(format) }, format }
    end

    def test_more_values_than_the_format_reads_are_refused
      assert_equal "\x01\0\x02".b, pack("!bxXhb <", 1, 2)
      assert_equal "wrong number of arguments (given 2, expected 1)", refusal { pack("bx Xi4<", 1, 2) }
      assert_equal "wrong number of arguments (given 1, expected 0)", refusal { pack("x", 1) }
      assert_equal "wrong number of arguments (given 5, expected 4)", refusal { PACKING.pack("bb", [1, 2, 3], 2) }
    end

    def test_unpack_starts_at_a_position_counted_from_one_or_from_the_end
      data = "\x01\x02\x03"

      assert_equal [1, 2], unpack("b", data)
      assert_equal [2, 3], unpack("b", data, 2)
      assert_equal [2, 3], unpack("b", data, 2.9)
      assert_equal [3, 4], unpack("b", data, -1)
      assert_equal [1, 2], unpack("b", data, -3)
      assert_equal [4], unpack("", data, 4)
    end

    def test_unpack_refuses_a_position_outside_the_data
      [0, 5, -4, -5].each do |position|
        assert_equal "initial position out of string", refusal { unpack("", "abc", position) }, position.to_s
      end
    end

    def test_unpack_refuses_data_that_ends_too_soon
      [["i4", "abc"], ["b", ""], ["!4 b i4", "abcdefg"], ["s1", "\x03ab"], ["s1", ""], ["zb", "ab"], ["z ", "ab"]].each do |format, data|
        assert_equal "data string too short", refusal { unpack(format, data) }, "#{format} #{data.inspect}"
      end
      assert_equal ["ab", 4], unpack("s1", "\x02ab")
      # A length is unsigned, so 8 bytes of ones are no length that fits.
      assert_equal "data string too short", refusal { unpack("s8", "\xFF" * 8) }
    end

    def test_what_is_packed_and_unpacked_is_binary
      assert_equal Encoding::BINARY, pack("c2", "é").encoding
      assert_equal Encoding::BINARY, pack("").encoding
      unpack("c1 z s1", "a\xC3\0\x01b").first(3).each { |string| assert_equal Encoding::BINARY, string.encoding }
    end
  end
end
