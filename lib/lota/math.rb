# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "deprecation"
require_relative "math/bezier_curve"
require_relative "math/random_generator"
require_relative "math/transform"

module Lota
  module Math
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.random(min = nil, max = nil)
      generator.random(min, max)
    end

    def self.random_normal(stddev = nil, mean = nil)
      generator.random_normal(stddev, mean)
    end

    def self.random_seed=(seed)
      generator.seed = seed
    end

    def self.random_seed
      generator.seed
    end

    def self.random_state
      generator.state
    end

    def self.random_state=(state)
      generator.state = state
    end

    def self.color_to_bytes(r, g = (alone = true) && nil, b = nil, a = nil)
      r, g, b, a = components(r, g, b, a, alone)
      bytes = [r, g, b].map { |c| ((clamp01(c) * 255) + 0.5).floor }
      a.nil? ? bytes : [*bytes, ((clamp01(a) * 255) + 0.5).floor]
    end

    def self.color_from_bytes(r, g = (alone = true) && nil, b = nil, a = nil)
      r, g, b, a = components(r, g, b, a, alone)
      fractions = [r, g, b].map { |c| clamp01((Lua.check_number(c) + 0.5).floor / 255.0).to_f }
      a.nil? ? fractions : [*fractions, clamp01((Lua.check_number(a) + 0.5).floor / 255.0).to_f]
    end

    def self.gamma_to_linear(r, g = (alone = true) && nil, b = nil, a = nil)
      convert_color(components(r, g, b, a, alone)) { |c| Native::Math.gamma_to_linear(c) }
    end

    def self.linear_to_gamma(r, g = (alone = true) && nil, b = nil, a = nil)
      convert_color(components(r, g, b, a, alone)) { |c| Native::Math.linear_to_gamma(c) }
    end

    def self.convex?(*coordinates)
      Native::Math.convex?(coordinates_of(coordinates))
    end

    def self.triangulate(*coordinates)
      Native::Math.triangulate(coordinates_of(coordinates))
    end

    def self.perlin_noise(x, y = nil, z = nil, w = nil)
      if !w.nil? then Native::Math.perlin_noise4(x, number(y), number(z), w)
      elsif !z.nil? then Native::Math.perlin_noise3(x, number(y), z)
      elsif !y.nil? then Native::Math.perlin_noise2(x, y)
      else Native::Math.perlin_noise1(x)
      end
    end

    def self.simplex_noise(x, y = nil, z = nil, w = nil)
      if !w.nil? then Native::Math.simplex_noise4(x, number(y), number(z), w)
      elsif !z.nil? then Native::Math.simplex_noise3(x, number(y), z)
      elsif !y.nil? then Native::Math.simplex_noise2(x, y)
      else Native::Math.simplex_noise1(x)
      end
    end

    def self.noise(x, y = nil, z = nil, w = nil)
      Deprecation.mark("Lota::Math.noise", :function, :replaced, "Lota::Math.perlin_noise or Lota::Math.simplex_noise",
        where: Deprecation.where(caller_locations(1, 1)))
      if !w.nil? then Native::Math.perlin_noise4(x, number(y), number(z), w)
      elsif !z.nil? then Native::Math.perlin_noise3(x, number(y), z)
      elsif !y.nil? then Native::Math.simplex_noise2(x, y)
      else Native::Math.simplex_noise1(x)
      end
    end

    # The coordinates a function given +arguments+ reads, as LÖVE reads a
    # table in the first argument's place, or else every argument.
    private_class_method def self.coordinates_of(arguments)
      ListArgument.values(arguments) #: Array[number]
    end

    # LÖVE's own generator, the one wrap_Math.lua draws from
    # (src/modules/math/wrap_Math.lua:35), which raises RuntimeError when
    # the math module is not open.
    private_class_method def self.generator
      RandomGenerator.__send__(:from_native, Native::Math.random_generator)
    end

    # clamp01 (src/modules/math/wrap_Math.lua:31-33): +c+ no lower than 0
    # and no higher than 1, as math.min and math.max keep it, a Float
    # where it is one.
    private_class_method def self.clamp01(c)
      Lua.check_number(c).clamp(0.0, 1.0)
    end

    # The components of a color given as an Array, +r+, or one by one. An
    # Array comes +alone+, with nothing after it.
    private_class_method def self.components(r, g, b, a, alone)
      return [r, g, b, a] unless r.is_a?(Array)

      ArgumentCount.none_after(1, alone)
      r
    end

    # The red, green, and blue of +color+, each through the block when
    # it is given, and its alpha, as the FFI code's gammaToLinear and
    # linearToGamma make them (src/modules/math/wrap_Math.lua:153-181),
    # without the nils Lua returns for the components not given.
    private_class_method def self.convert_color(color)
      r, g, b, a = color
      converted = [r, g, b].map { |c| c.nil? ? nil : yield(clamp01(c)) }
      [*converted, a].reverse.drop_while(&:nil?).reverse
    end

    # A number, and not text, for the noise functions, which are calls through
    # LuaJIT's FFI: it converts no text.
    private_class_method def self.number(value)
      RandomGenerator.__send__(:number, value)
    end

    # SPDX-SnippetEnd
  end
end
