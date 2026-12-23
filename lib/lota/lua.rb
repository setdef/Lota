# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # What Lua makes of a value where LÖVE's C++ asks for a number or for text
  # (rule 43 of doc/contributors/design/translation.md). :nodoc:
  #
  # LuaJIT, which LÖVE runs, has its own rules for the number it reads from
  # text and for the text it writes for a number. Ruby's Float() reads what
  # LuaJIT reads but for the few forms handled here, so Lota needs no parser.
  #
  # LÖVE asks what a value is in two ways. +lua_isnumber+ and +lua_isstring+
  # count what Lua would convert, as number? and text? do. +lua_type+ doesn't,
  # and neither does Ruby's is_a?.
  module Lua
    # What Float() reads and LuaJIT refuses: Ruby's 1_000, and a hexadecimal
    # number with no digit after a leading point.
    REFUSED = /_|0x\.(?!\h)/i

    # The text LuaJIT reads as infinity and as NaN, which Float() refuses.
    INFINITE = /\A\s*(?<sign>[+-]?)inf(?:inity)?\s*\z/i
    NOT_A_NUMBER = /\A\s*[+-]?nan\s*\z/i

    # A binary number, which LuaJIT reads up to 64 digits of after the leading
    # zeros, and Float() refuses.
    BINARY = /\A\s*(?<sign>[+-]?)0b0*(?<digits>[01]{1,64})\s*\z/i

    # The whole numbers from here up have more than the 14 digits LuaJIT
    # writes, so it writes them with an exponent.
    EXPONENT_FROM = 10 ** 14

    # The names Lua's errors give the types of Ruby's values. A Symbol takes the
    # place of a string that's a name (rule 9).
    TYPE_NAMES = {
      NilClass => "nil",
      TrueClass => "boolean",
      FalseClass => "boolean",
      Integer => "number",
      Float => "number",
      String => "string",
      Symbol => "string",
      ::Array => "table",
      ::Hash => "table",
      Proc => "function",
    }.freeze

    # This library's folder, which the frames of its own methods are in.
    LIBRARY = "#{__dir__}/".freeze

    private_constant :REFUSED, :INFINITE, :NOT_A_NUMBER, :BINARY, :EXPONENT_FROM, :TYPE_NAMES, :LIBRARY

    # Whether +value+ is a number, or text Lua reads as one, as
    # +lua_isnumber+ answers.
    def self.number?(value)
      !number(value).nil?
    end

    # The number Lua reads from +value+, or nil where it can't, as
    # +lua_tonumber+ reads it. A number is returned as it is.
    def self.number(value)
      case value
      when Numeric then value #: Integer | Float
      when String then read(value.b)
      end
    end

    # The number Lua reads from +value+, or the TypeError Lota raises where
    # +luaL_checknumber+ raises LÖVE's error.
    def self.check_number(value)
      number(value) || raise(TypeError, bad_argument("number expected, got #{type_name(value)}"))
    end

    # The whole number Lua reads from +value+, cut toward 0, or the TypeError
    # Lota raises where +luaL_checkinteger+ raises LÖVE's error.
    def self.check_integer(value)
      check_number(value).to_i
    end

    # check_number of +value+, or +default+ for +nil+, as +luaL_optnumber+
    # reads it.
    def self.opt_number(value, default = nil)
      value.nil? ? default : check_number(value)
    end

    # check_integer of +value+, or +default+ for +nil+, as +luaL_optinteger+
    # reads it.
    def self.opt_integer(value, default = nil)
      value.nil? ? default : check_integer(value)
    end

    # Whether +value+ is text, or a number Lua writes as text, as
    # +lua_isstring+ answers.
    def self.text?(value)
      value.is_a?(String) || value.is_a?(Numeric)
    end

    # The text +value+ is, or that Lua writes for the number it is, as
    # +lua_tostring+ does: 10.0 as "10".
    def self.text(value)
      value.is_a?(String) ? value : write(value)
    end

    # The text of +value+, or TypeError where +luaL_checkstring+ raises LÖVE's
    # error.
    def self.check_text(value)
      raise TypeError, "wrong argument type #{value.class} (expected String)" unless text?(value)

      text = value #: text_or_number
      text(text)
    end

    # Lua's name for +value+'s type.
    def self.type_name(value)
      TYPE_NAMES.fetch(value.class, "userdata")
    end

    # The number LuaJIT reads from the bytes +text+, or nil.
    private_class_method def self.read(text)
      return nil if REFUSED.match?(text)

      Float(text, exception: false) || read_infinite(text) || read_binary(text)
    end

    private_class_method def self.read_infinite(text)
      return Float::NAN if NOT_A_NUMBER.match?(text)

      match = INFINITE.match(text) or return nil
      (match[:sign] == "-") ? -Float::INFINITY : Float::INFINITY
    end

    private_class_method def self.read_binary(text)
      match = BINARY.match(text) or return nil
      "#{match[:sign]}#{match[:digits]}".to_i(2).to_f
    end

    # +number+ as LuaJIT writes it, which is C's "%.14g" of a double.
    private_class_method def self.write(number)
      return number.to_s if number.is_a?(Integer) && number.abs < EXPONENT_FROM

      double = Float(number) #: Float
      return double.to_s.downcase.delete_suffix("inity") unless double.finite?

      format("%.14g", double)
    end

    # LÖVE's words for a bad argument, with the name of the method the game
    # called where a backtrace shows it. They leave out the argument's
    # position, which this can't know: a method may pass its arguments to the
    # engine in another order.
    private_class_method def self.bad_argument(problem)
      method = called_method
      "bad argument#{" to '#{method}'" if method} (#{problem})"
    end

    # Lota's name for the method the game called: the outermost of the
    # library's frames that lead here, or nil where that's one of this
    # module's, as when a test calls it. Ruby names a method Lota takes from
    # Lota::Info for that module, and a game calls it on Lota.
    private_class_method def self.called_method
      frame = caller_locations.take_while { |location| location.absolute_path&.start_with?(LIBRARY) }.last
      return nil if frame.nil? || frame.absolute_path == __FILE__

      frame.label.to_s[/\bLota\b[\w:]*[.#].+\z/]&.sub(/#initialize\z/, ".new")&.sub("Lota::Info#", "Lota.")
    end
  end
end
