// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// What the files of love.graphics' hand-written bindings share. A binding
// file takes too long to compile as one for a change to it to be built and
// checked within a minute, so they are four, by what they bind: drawing
// objects (graphics_drawing.cpp), text (graphics_text.cpp), the renderer
// (graphics_renderer.cpp), and the rest (graphics.cpp).

#ifndef LOTA_NATIVE_GRAPHICS_MODULE_HPP
#define LOTA_NATIVE_GRAPHICS_MODULE_HPP

#include "native/binding.hpp"
#include "native/ruby.hpp"

#include "common/Exception.h"
#include "common/Matrix.h"
#include "common/Module.h"
#include "graphics/Graphics.h"
#include "math/Transform.h"

#include <array>
#include <cstddef>
#include <tuple>
#include <vector>

namespace lota::native {

// Each defines its part's classes and methods on <native>, and its module
// functions on <native>::Graphics (define_graphics).
void define_graphics_drawing(const Rice::Module &native);
void define_graphics_text(const Rice::Module &native);
void define_graphics_renderer(const Rice::Module &native);

namespace graphics_module {

using love::graphics::Graphics;

constexpr const char *MODULE = "Lota::Graphics";

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below, and changed to take its
// arguments from Rice instead of a lua_State.

// The graphics module, on the main thread only (ADR 007).
inline Graphics &graphics() {
  require_main_thread(MODULE);
  auto *instance = love::Module::getInstance<Graphics>(love::Module::M_GRAPHICS);
  if (instance == nullptr) {
    throw love::Exception("%s is not open.", MODULE);
  }
  return *instance;
}

// luax_checkgraphicscreated (wrap_Graphics.cpp:56-61): the module, once
// it has a window to draw in.
inline Graphics &created_graphics() {
  Graphics &instance = graphics();
  if (!instance.isCreated()) {
    throw love::Exception("%s cannot function without a window.", MODULE);
  }
  return instance;
}

// A Ruby number, read as a float, as luaL_checknumber and LÖVE's casts
// read each number of a color or a placement.
inline float to_float(const Rice::Object &number) {
  return static_cast<float>(ruby::read<NumberOrText<double>>(number));
}

// The elements of +array+.
inline std::vector<Rice::Object> elements(const Rice::Array &array) {
  std::vector<Rice::Object> values;
  for (const auto item : array) {
    values.emplace_back(item.value());
  }
  return values;
}

// The placement LÖVE builds from a position, an angle, scale factors,
// origin offsets, and shearing factors, each read as a float
// (luax_checkstandardtransform, wrap_SpriteBatch.h:33-64, and w_printf),
// from an Array of those nine numbers in that order.
inline love::Matrix4 placement_of(const Rice::Array &numbers) {
  constexpr std::size_t count = 9;
  const std::vector<Rice::Object> given = elements(numbers);
  std::array<float, count> values{};
  for (std::size_t index = 0; index < count; index++) {
    values.at(index) = to_float(given.at(index));
  }
  return std::apply([](auto... value) { return love::Matrix4(value...); }, values);
}

// luax_checkstandardtransform (wrap_SpriteBatch.h:32-64): the matrix of a
// Transform, or the placement placement_of builds from the nine numbers
// Lota::Graphics passes in its place.
inline love::Matrix4 standard_transform(const Rice::Object &placement) {
  if (ruby::is_kind_of(placement, Rice::Data_Type<love::math::Transform>::klass())) {
    return ruby::read<love::math::Transform *>(placement)->getMatrix();
  }
  return placement_of(Rice::Array(placement));
}

// SPDX-SnippetEnd

} // namespace graphics_module

} // namespace lota::native

#endif // LOTA_NATIVE_GRAPHICS_MODULE_HPP
