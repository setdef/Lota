# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/lua"

module Lota
  # Lua's conversions between numbers and text. What each case expects is what
  # lua_isnumber, lua_tonumber, and lua_tostring gave for it in the LuaJIT of
  # love-apple-dependencies at a5522634, on macOS on arm64.
  class LuaTest < Minitest::Test
    READ_AS_FLOAT_READS_THEM = {
      "10" => 10.0,
      " 10 " => 10.0,
      "\t10\n" => 10.0,
      "\f10" => 10.0,
      "10\v" => 10.0,
      "017" => 17.0,
      "+5" => 5.0,
      "-.5" => -0.5,
      "1." => 1.0,
      "1.e3" => 1000.0,
      "1.5e-3" => 0.0015,
      "1E3" => 1000.0,
      "0x10" => 16.0,
      "0X1f" => 31.0,
      "-0x10" => -16.0,
      "0x1.8" => 1.5,
      "0x.8" => 0.5,
      "0x1p-2" => 0.25,
      "0x1e3" => 483.0,
      "9007199254740993" => 9_007_199_254_740_992.0,
      "1e400" => Float::INFINITY,
      "1e-400" => 0.0,
    }.freeze

    READ_WHERE_FLOAT_REFUSES = {
      "inf" => Float::INFINITY,
      "-inf" => -Float::INFINITY,
      " +Infinity " => Float::INFINITY,
      "0b101" => 5.0,
      "-0B11" => -3.0,
      " +0b1 " => 1.0,
      "0b0" => 0.0,
      "0b#{'1' * 64}" => 2.0 ** 64,
      "0b#{'0' * 70}1" => 1.0,
    }.freeze

    REFUSED = [
      "",
      "  ",
      "abc",
      "10abc",
      "1 2",
      "1,5",
      "- 5",
      "--5",
      "1e",
      ".",
      "0x",
      "0b",
      "0b102",
      "0b1.1",
      "0b1e2",
      "0o17",
      "10LL",
      "10i",
      "infin",
      "0xinf",
      "nan(1)",
      "0x-5",
      "10\0",
      "\u00a010",
      "0b#{'1' * 65}",
  ].freeze

    REFUSED_WHERE_FLOAT_READS = %w[1_000 0x1_0 0x. 0x.p1].freeze

    WRITTEN = {
      42 => "42",
      10.0 => "10",
      0.1 => "0.1",
      0.1 + 0.2 => "0.3",
      1.0 / 3 => "0.33333333333333",
      -0.0 => "-0",
      123_456.789 => "123456.789",
      1e-5 => "1e-05",
      0.0001 => "0.0001",
      5e-324 => "4.9406564584125e-324",
      99_999_999_999_999 => "99999999999999",
      100_000_000_000_000 => "1e+14",
      1e15 => "1e+15",
      123_456_789_012_345 => "1.2345678901234e+14",
      Float::INFINITY => "inf",
      -Float::INFINITY => "-inf",
      Float::NAN => "nan",
    }.freeze

    def test_it_reads_the_text_lua_reads
      READ_AS_FLOAT_READS_THEM.merge(READ_WHERE_FLOAT_REFUSES).each do |text, number|
        assert_equal number, Lua.number(text), text.inspect
        assert Lua.number?(text), text.inspect
      end
    end

    def test_it_reads_nan
      %w[nan -NaN].each { |text| assert_predicate Lua.number(text), :nan?, text }
    end

    def test_it_refuses_the_text_lua_refuses
      [*REFUSED, *REFUSED_WHERE_FLOAT_READS].each do |text|
        assert_nil Lua.number(text), text.inspect
        refute Lua.number?(text), text.inspect
      end
    end

    # Why Lota::Lua has forms of its own beside Float(). One of these that
    # Float() comes to read as LuaJIT does needs none.
    def test_float_differs_on_each_form_handled_apart
      READ_WHERE_FLOAT_REFUSES.each_key { |text| assert_nil Float(text, exception: false), text }
      REFUSED_WHERE_FLOAT_READS.each { |text| refute_nil Float(text, exception: false), text }
    end

    def test_a_number_stays_as_it_is
      assert_same 42, Lua.number(42)
      assert_in_delta 0.1, Lua.number(0.1), 0
    end

    def test_nothing_else_is_a_number
      [nil, true, :ten, [10]].each { |value| assert_nil Lua.number(value) }
    end

    def test_it_reads_text_of_any_encoding
      assert_nil Lua.number("10".encode("UTF-16LE"))
      assert_nil Lua.number("\xFF10")
    end

    def test_it_writes_a_number_as_lua_writes_it
      WRITTEN.each { |number, text| assert_equal text, Lua.text(number) }
    end

    def test_text_stays_as_it_is
      text = +"Score"

      assert_same text, Lua.text(text)
    end

    def test_checking_text_returns_it_or_raises
      assert_equal "10", Lua.check_text(10.0)

      [nil, true, :fill, ["Score"]].each do |value|
        error = assert_raises(TypeError) { Lua.check_text(value) }

        assert_equal "wrong argument type #{value.class} (expected String)", error.message
      end
    end

    def test_a_whole_number_is_cut_toward_zero
      assert_equal [2, -2, 16, 3], ["2.9", -2.9, "0x10", 3].map { |value| Lua.check_integer(value) }
      assert_raises(TypeError) { Lua.check_integer(nil) }
    end

    # Lua's false is no missing argument, so it raises.
    def test_an_optional_number_is_its_default_when_nil
      assert_equal [1, nil, 16.0], [Lua.opt_number(nil, 1), Lua.opt_number(nil), Lua.opt_number("0x10", 1)]
      assert_equal [1, nil, 2], [Lua.opt_integer(nil, 1), Lua.opt_integer(nil), Lua.opt_integer("2.9", 1)]
      assert_raises(TypeError) { Lua.opt_number(false, 1) }
      assert_raises(TypeError) { Lua.opt_integer("two", 1) }
    end

    def test_text_and_numbers_are_text
      ["Score", 42, 0.1].each { |value| assert Lua.text?(value) }
      [nil, true, :fill, ["Score"]].each { |value| refute Lua.text?(value) }
    end

    def test_checking_returns_the_number
      assert_in_delta 16.0, Lua.check_number("0x10"), 0
    end

    # Called from outside any of Lota's methods, so the message has no name.
    def test_checking_raises_loves_error
      {
        "ten" => "string",
        nil => "nil",
        true => "boolean",
        [] => "table",
        {} => "table",
        proc {} => "function",
        ::Object.new => "userdata",
      }.each do |value, type|
        error = assert_raises(TypeError) { Lua.check_number(value) }

        assert_equal "bad argument (number expected, got #{type})", error.message
      end
    end
  end
end
