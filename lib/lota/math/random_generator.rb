# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Math
    class RandomGenerator < Object
      # Wraps a RandomGenerator the engine made, such as the one
      # Lota::Math draws from.
      private_class_method def self.from_native(native)
        generator = allocate
        generator.instance_variable_set(:@native, native)
        generator
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      #--
      def self.new(low = (unseeded = true) && nil, high = nil)
        raise "Lota::Math is not open." unless Native::Math.open?

        generator = from_native(Native::RandomGenerator.new)
        generator.seed = [low, high] unless unseeded
        generator
      end

      def random(min = nil, max = nil)
        r = @native.random
        if !max.nil?
          low = RandomGenerator.__send__(:number, min) #: Float | Integer
          high = Lua.check_number(max)
          whole = (r * (high.to_f - low + 1)).floor
          # The same sum either way, which Steep types for each kind of bound.
          case low
          when Integer then whole + low
          else whole + low
          end
        elsif !min.nil?
          bound = RandomGenerator.__send__(:number, min) #: Float | Integer
          (r * bound).floor + 1
        else
          r
        end
      end

      def random_normal(stddev = nil, mean = nil)
        @native.random_normal(stddev && RandomGenerator.__send__(:number, stddev), mean && RandomGenerator.__send__(:number, mean))
      end

      def seed=(seed)
        low, high = ArgumentCount.written(seed, 1..2)
        @native.set_seed(Lua.check_number(low), high)
      end

      def seed
        @native.seed
      end

      def state
        @native.state
      end

      def state=(state)
        @native.state = state
      end

      # A bound or a seed, which must be a number, as getrandom and
      # randomNormal check.
      private_class_method def self.number(value)
        case value
        when Integer, Float then value
        else raise TypeError, "wrong argument type #{value.class} (expected Float or Integer)"
        end
      end

      # SPDX-SnippetEnd
    end
  end
end
