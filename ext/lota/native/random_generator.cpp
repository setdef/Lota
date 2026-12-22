// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/random_generator.hpp"

#include "native/binding.hpp"
#include "native/errors.hpp"

#include "math/RandomGenerator.h"

#include "common/int.h"

#include <bit>
#include <cmath>
#include <optional>

namespace lota::native {

using love::math::RandomGenerator;

namespace {

// The overload of random() with no range: a double in [0, 1)
// (RandomGenerator.h), which w_RandomGenerator__random calls
// (wrap_RandomGenerator.cpp:69-74). It is returned, not stored in a
// variable, because Rice keeps a method passed as an lvalue by reference
// (define_method forwards Method_T&&, and rice/detail/NativeMethod.hpp:82
// stores a Method_T), so a local would dangle once the binding returned.
using UnitRandom = double (RandomGenerator::*)();
constexpr UnitRandom unit_random() { return &RandomGenerator::random; }

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++ and Lua, as cited below, and changed to take its
// arguments from Rice instead of a lua_State.

// checkrandomseed_part (vendor/love/src/modules/math/
// wrap_RandomGenerator.cpp:36-47): a seed part may not be infinite or NaN,
// and is cast to the integer type as LÖVE casts it. luaL_argerror's
// "invalid random seed" becomes Ruby's ArgumentError.
template <typename T> T seed_part(double number) {
  if (std::isinf(number) || std::isnan(number)) {
    raise_argument_error("invalid random seed");
  }
  return static_cast<T>(number);
}

// w_RandomGenerator_setSeed (wrap_RandomGenerator.cpp:88-93), through
// luax_checkrandomseed (lines 49-62): a seed of two 32-bit halves when
// +high+ is given, or of one 64-bit number when it is not. RandomGenerator::
// Seed is a union of the 64-bit number and its halves, low and high in the
// machine's order (RandomGenerator.h:46-59), so writing the halves is
// writing the number whose high 32 bits are +high+ and low 32 bits +low+;
// the seed is made from that number, without reaching into the union.
void set_seed(RandomGenerator &rng, NumberOrText<double> low,
              std::optional<NumberOrText<double>> high) {
  constexpr unsigned half = 32U;
  love::uint64 number = 0;
  if (high.has_value()) {
    number = (static_cast<love::uint64>(seed_part<love::uint32>(high.value().value)) << half) |
             seed_part<love::uint32>(low.value);
  } else {
    number = seed_part<love::uint64>(low.value);
  }
  rng.setSeed(std::bit_cast<RandomGenerator::Seed>(number));
}

// w_RandomGenerator_getSeed (wrap_RandomGenerator.cpp:95-102): the seed's
// low and high 32 bits, which LÖVE reads from the halves of its union
// (RandomGenerator.h:46-59), as the halves of the 64-bit number, without
// reaching into the union. Each is a uint32 in LÖVE's C++, so each is an
// Integer (rule 14 of doc/contributors/design/translation.md), in an Array of
// the two (rule 4).
Rice::Array get_seed(const RandomGenerator &rng) {
  constexpr unsigned half = 32U;
  constexpr love::uint64 low_bits = 0xFFFFFFFFULL;
  const auto number = std::bit_cast<love::uint64>(rng.getSeed());
  Rice::Array results;
  results.push(static_cast<long long>(number & low_bits), false);
  results.push(static_cast<long long>(number >> half), false);
  return results;
}

// RandomGenerator:randomNormal, in the FFI code LÖVE runs under LuaJIT,
// which replaces w_RandomGenerator_randomNormal
// (wrap_RandomGenerator.lua:82-93): a standard deviation of 1 and a mean
// of 0 when either is nil, then the FFI function's
// rng->randomNormal(stddev) + mean (wrap_RandomGenerator.cpp:133-137).
double random_normal(RandomGenerator &rng, std::optional<NumberOnly<double>> stddev,
                     std::optional<NumberOnly<double>> mean) {
  return rng.randomNormal(value_or(stddev, 1)) + value_or(mean, 0);
}

// SPDX-SnippetEnd

} // namespace

// love::math::RandomGenerator, whose other methods the generator binds
// from LÖVE's wrap functions (ext/lota/native/generated/math.cpp).
// RandomGenerator:random's ranges are Lua in LÖVE (wrap_RandomGenerator.lua:
// 33-49), so they are Ruby's to port (Lota::Math::RandomGenerator#random),
// setSeed reads its seed's two halves at a position LÖVE computes
// (wrap_RandomGenerator.cpp:49-62 and 88-93), and getSeed pushes them from
// its union (lines 95-102), so those are bound here.
void define_random_generator(const Rice::Module &native) {
  Methods(define_engine_class<RandomGenerator>(native, "RandomGenerator"))
      // love.math.newRandomGenerator() with no seed: Math::newRandomGenerator
      // is `new RandomGenerator()` (vendor/love/src/modules/math/
      // MathModule.cpp:216-219), and the wrapper adopts its reference.
      .constructor(Rice::Constructor<RandomGenerator>())
      // LÖVE's _random, under the name of the Lua RandomGenerator:random
      // that wraps it (wrap_RandomGenerator.lua:46-49).
      .method("random", unit_random())
      .method("set_seed", &set_seed, Rice::Arg("low"),
              Rice::Arg("high") = std::optional<NumberOrText<double>>())
      .method("seed", &get_seed)
      .method("random_normal", &random_normal,
              Rice::Arg("stddev") = std::optional<NumberOnly<double>>(),
              Rice::Arg("mean") = std::optional<NumberOnly<double>>());
}

} // namespace lota::native
