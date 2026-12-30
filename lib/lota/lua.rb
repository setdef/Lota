# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Lua # :nodoc: all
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

    def self.number?(value)
      !number(value).nil?
    end

    def self.number(value)
      case value
      when Numeric then value #: Integer | Float
      when String then read(value.b)
      end
    end

    def self.check_number(value)
      number(value) || raise(TypeError, bad_argument("number expected, got #{type_name(value)}"))
    end

    def self.check_integer(value)
      check_number(value).to_i
    end

    def self.opt_number(value, default = nil)
      value.nil? ? default : check_number(value)
    end

    def self.opt_integer(value, default = nil)
      value.nil? ? default : check_integer(value)
    end

    def self.text?(value)
      value.is_a?(String) || value.is_a?(Numeric)
    end

    def self.text(value)
      value.is_a?(String) ? value : write(value)
    end

    def self.check_text(value)
      raise TypeError, "wrong argument type #{value.class} (expected String)" unless text?(value)

      text = value #: text_or_number
      text(text)
    end

    def self.type_name(value)
      TYPE_NAMES.fetch(value.class, "userdata")
    end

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

    private_class_method def self.write(number)
      return number.to_s if number.is_a?(Integer) && number.abs < EXPONENT_FROM

      double = Float(number) #: Float
      return double.to_s.downcase.delete_suffix("inity") unless double.finite?

      format("%.14g", double)
    end

    private_class_method def self.bad_argument(problem)
      method = called_method
      "bad argument#{" to '#{method}'" if method} (#{problem})"
    end

    private_class_method def self.called_method
      frame = caller_locations.take_while { |location| location.absolute_path&.start_with?(LIBRARY) }.last
      return nil if frame.nil? || frame.absolute_path == __FILE__

      # The outermost frame of Lota's is a method a game calls, which a
      # label names in full.
      label = frame.label #: String
      name = label[/\bLota\b[\w:]*[.#].+\z/] #: String
      name.sub(/#initialize\z/, ".new").sub("Lota::Info#", "Lota.")
    end
  end
  private_constant :Lua
end
