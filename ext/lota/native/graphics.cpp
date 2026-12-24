// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/graphics.hpp"
#include "native/binding.hpp"
#include "native/errors.hpp"
#include "native/graphics_module.hpp"
#include "native/math.hpp"
#include "native/ruby.hpp"

#include "common/Color.h"
#include "common/Exception.h"
#include "common/Matrix.h"
#include "common/Module.h"
#include "common/Optional.h"
#include "common/Vector.h"
#include "common/math.h"
#include "graphics/Graphics.h"
#include "graphics/renderstate.h"
#include "math/Transform.h"

#include <algorithm>
#include <cstddef>
#include <optional>
#include <span>
#include <string>
#include <utility>
#include <vector>

namespace lota::native {

using graphics_module::elements;
using graphics_module::graphics;
using graphics_module::MODULE;
using graphics_module::placement_of;
using graphics_module::to_float;
using love::graphics::Graphics;

namespace {

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below, and changed to take its
// arguments from Rice instead of a lua_State.

// luaopen_love_graphics (vendor/love/src/modules/graphics/
// wrap_Graphics.cpp:4252-4271) creates the module with
// Graphics::createInstance, which picks the first renderer that works and
// throws if none does. The module then lives as long as the process, as
// LÖVE's lives until the game quits; opening it again changes nothing.
void open() {
  require_main_thread(MODULE);
  if (love::Module::getInstance<Graphics>(love::Module::M_GRAPHICS) == nullptr) {
    Graphics::createInstance();
  }
}

// Whether the module is open, as boot.lua and callbacks.lua ask with
// "if love.graphics".
bool is_open() {
  require_main_thread(MODULE);
  return love::Module::getInstance<Graphics>(love::Module::M_GRAPHICS) != nullptr;
}

// w__setGammaCorrect, w__setLowPowerPreferred, w__getDefaultRenderers, and
// w__setRenderers (vendor/love/src/modules/love/love.cpp:354-437), which
// boot.lua calls before the module opens. Renderers go by their names in
// graphics/Graphics.cpp:3037-3043; setRenderers skips a name it does not
// know, as w__setRenderers does.
void set_gamma_correct(bool gamma_correct) {
  require_main_thread(MODULE);
  love::graphics::setGammaCorrect(gamma_correct);
}

void set_low_power_preferred(bool preferred) {
  require_main_thread(MODULE);
  love::graphics::setLowPowerPreferred(preferred);
}

Rice::Array default_renderers() {
  require_main_thread(MODULE);
  const std::vector<love::graphics::Renderer> &renderers = love::graphics::getDefaultRenderers();
  Rice::Array names = ruby::array_with_room(renderers.size());
  for (const love::graphics::Renderer renderer : renderers) {
    const char *name = nullptr;
    if (love::graphics::getConstant(renderer, name)) {
      names.push(std::string(name), false);
    }
  }
  return names;
}

// The names arrive as a Ruby Array of Strings: a std::vector parameter
// would make Rice define a Ruby class for it, and Rice converts an Array
// only by value, which this function then owns.
void set_renderers(Rice::Array names) {
  require_main_thread(MODULE);
  const Rice::Array list = std::move(names);
  std::vector<love::graphics::Renderer> renderers;
  for (const auto item : list) {
    const std::string name = Rice::String(item.value()).str();
    love::graphics::Renderer renderer = love::graphics::RENDERER_NONE;
    if (love::graphics::getConstant(name.c_str(), renderer)) {
      renderers.push_back(renderer);
    }
  }
  love::graphics::setRenderers(renderers);
}

// w_clear with a color (wrap_Graphics.cpp:117-125 and 144-145): LÖVE reads
// each component as a float, and clears the stencil to 0 and the depth to
// 1.
void clear(NumberOrText<double> red, NumberOrText<double> green, NumberOrText<double> blue,
           NumberOrText<double> alpha) {
  const love::ColorD color(static_cast<float>(red.value), static_cast<float>(green.value),
                           static_cast<float>(blue.value), static_cast<float>(alpha.value));
  graphics().clear(love::graphics::OptionalColorD(color), love::OptionalInt(0),
                   love::OptionalDouble(1.0));
}

// The stencil and the depth w_clear clears after its colors
// (wrap_Graphics.cpp:129-142): each to the number given, not at all for
// false, and to 0 and 1 for true or anything else.
love::OptionalInt clear_stencil(const Rice::Object &stencil) {
  love::OptionalInt clearstencil(0);
  if (ruby::is_boolean(stencil)) {
    clearstencil.hasValue = ruby::is_true(stencil);
  } else if (ruby::is_numeric(stencil)) {
    clearstencil.value = ruby::read<NumberOrText<int>>(stencil);
  }
  return clearstencil;
}

love::OptionalDouble clear_depth(const Rice::Object &depth) {
  love::OptionalDouble cleardepth(1.0);
  if (ruby::is_boolean(depth)) {
    cleardepth.hasValue = ruby::is_true(depth);
  } else if (ruby::is_numeric(depth)) {
    cleardepth.value = ruby::read<NumberOrText<double>>(depth);
  }
  return cleardepth;
}

// w_clear's forms without a table (wrap_Graphics.cpp:69-148), with what
// follows the color, as Lota::Graphics.clear passes them in an Array: the
// color, nil for LÖVE's false, which leaves the color, or an Array of its
// four components, each read as a float; then the stencil and the depth
// (clear_stencil, clear_depth).
void clear_buffers(Rice::Array arguments) {
  const Rice::Array given = std::move(arguments);
  const Rice::Object color = ruby::entry(given, 0);
  love::graphics::OptionalColorD clearcolor;
  if (!ruby::is_nil(color)) {
    const Rice::Array components(color.value());
    const auto component = [&components](long index) -> double {
      return static_cast<float>(ruby::read<NumberOrText<double>>(ruby::entry(components, index)));
    };
    clearcolor = love::graphics::OptionalColorD(
        love::ColorD(component(0), component(1), component(2), component(3)));
  }

  graphics().clear(clearcolor, clear_stencil(ruby::entry(given, 1)),
                   clear_depth(ruby::entry(given, 2)));
}

// w_clear's form with tables (wrap_Graphics.cpp:80-113 and 129-147), as
// Lota::Graphics.clear passes it in an Array, as clear_buffers takes its
// form: an Array of a color for each canvas being drawn to, each nil,
// which leaves that canvas's color, or an Array of its four components,
// read as doubles, as LÖVE reads a table's; then the stencil and the depth
// (clear_stencil, clear_depth).
void clear_canvases(Rice::Array arguments) {
  const Rice::Array form = std::move(arguments);
  const Rice::Array given(ruby::entry(form, 0).value());
  std::vector<love::graphics::OptionalColorD> clearcolors;
  const long count = given.size();
  clearcolors.reserve(static_cast<std::size_t>(count));
  for (long index = 0; index < count; index++) {
    const Rice::Object color = ruby::entry(given, index);
    if (ruby::is_nil(color)) {
      clearcolors.emplace_back();
      continue;
    }
    const Rice::Array components(color.value());
    const auto component = [&components](long position) -> double {
      return ruby::read<NumberOrText<double>>(ruby::entry(components, position));
    };
    clearcolors.emplace_back(love::ColorD(component(0), component(1), component(2), component(3)));
  }

  graphics().clear(clearcolors, clear_stencil(ruby::entry(form, 1)),
                   clear_depth(ruby::entry(form, 2)));
}

// luax_optboolean (src/common/runtime.cpp:270-275): +value+ when it is
// true or false, and true for anything else.
bool optboolean(const Rice::Object &value) {
  return ruby::is_boolean(value) ? ruby::is_true(value) : true;
}

// w_discard (wrap_Graphics.cpp:152-175), of the color and the depth and
// stencil, as Lota::Graphics.discard passes them in an Array: discards the
// contents of each canvas the color names, when it is an Array, or of
// every canvas set, or the window, by one value; then of the depth and
// stencil buffers. Each value is read as luax_optboolean reads it.
void discard(Rice::Array arguments) {
  const Rice::Array given = std::move(arguments);
  Graphics &instance = graphics();
  const Rice::Object color = ruby::entry(given, 0);
  std::vector<bool> colorbuffers;
  if (ruby::is_array(color)) {
    const Rice::Array list(color.value());
    for (long i = 0; i < ruby::length(list); i++) {
      colorbuffers.push_back(optboolean(ruby::entry(list, i)));
    }
  } else {
    const bool discardcolor = optboolean(color);
    const std::size_t numbuffers =
        std::max(static_cast<std::size_t>(1), instance.getRenderTargets().colors.size());
    colorbuffers = std::vector<bool>(numbuffers, discardcolor);
  }
  instance.discard(colorbuffers, optboolean(ruby::entry(given, 1)));
}

// luax_checkblendop and luax_checkblendfactor (wrap_Graphics.cpp:
// 2688-2704): the blend operation or factor +name+ names.
love::graphics::BlendOperation blend_operation(const std::string &name) {
  love::graphics::BlendOperation op = love::graphics::BLENDOP_ADD;
  if (!love::graphics::getConstant(name.c_str(), op)) {
    raise_enum_error("blend operation", love::graphics::getConstants(op), name);
  }
  return op;
}

love::graphics::BlendFactor blend_factor(const std::string &name) {
  love::graphics::BlendFactor factor = love::graphics::BLENDFACTOR_ZERO;
  if (!love::graphics::getConstant(name.c_str(), factor)) {
    raise_enum_error("blend factor", love::graphics::getConstants(factor), name);
  }
  return factor;
}

// w_setBlendState (wrap_Graphics.cpp:2722-2748): blending off for no
// names; for three, one operation and a source and a destination factor,
// each for the color and the alpha alike; and for six, the color's and
// the alpha's operation, then their source factors, then their
// destination factors, in LÖVE's order. Lota::Graphics.blend_state= passes
// no other count.
void set_blend_state(Rice::Array names) {
  const Rice::Array list = std::move(names);
  long index = 0;
  const auto next = [&list, &index] {
    return Rice::String(ruby::entry(list, index++).value()).str();
  };
  love::graphics::BlendState state;
  if (ruby::length(list) > 0) {
    state.enable = true;
    constexpr long long_form = 4;
    if (ruby::length(list) >= long_form) {
      state.operationRGB = blend_operation(next());
      state.operationA = blend_operation(next());
      state.srcFactorRGB = blend_factor(next());
      state.srcFactorA = blend_factor(next());
      state.dstFactorRGB = blend_factor(next());
      state.dstFactorA = blend_factor(next());
    } else {
      state.operationRGB = state.operationA = blend_operation(next());
      state.srcFactorRGB = state.srcFactorA = blend_factor(next());
      state.dstFactorRGB = state.dstFactorA = blend_factor(next());
    }
  }
  graphics().setBlendState(state);
}

// w_getBlendState (wrap_Graphics.cpp:2750-2770): the color's and the
// alpha's operation, source factor, and destination factor, in
// setBlendState's order, or six nils while blending is off.
Rice::Array blend_state() {
  const love::graphics::BlendState &state = graphics().getBlendState();
  constexpr std::size_t count = 6;
  Rice::Array results = ruby::array_with_room(count);
  if (!state.enable) {
    for (std::size_t i = 0; i < count; i++) {
      results.push(Rice::Object(), false);
    }
    return results;
  }
  const auto push_operation = [&results](love::graphics::BlendOperation op) {
    const char *str = nullptr;
    if (!love::graphics::getConstant(op, str)) {
      throw love::Exception("unknown blend operation");
    }
    results.push(Rice::String(str), false);
  };
  const auto push_factor = [&results](love::graphics::BlendFactor factor) {
    const char *str = nullptr;
    if (!love::graphics::getConstant(factor, str)) {
      throw love::Exception("unknown blend factor");
    }
    results.push(Rice::String(str), false);
  };
  push_operation(state.operationRGB);
  push_operation(state.operationA);
  push_factor(state.srcFactorRGB);
  push_factor(state.srcFactorA);
  push_factor(state.dstFactorRGB);
  push_factor(state.dstFactorA);
  return results;
}

// w_setColor with three or four numbers (wrap_Graphics.cpp:2512-2536):
// LÖVE reads each as a float; the renderer clamps them to 0 through 1
// (metal/Graphics.mm:1838-1846).
void set_color(NumberOrText<double> red, NumberOrText<double> green, NumberOrText<double> blue,
               NumberOrText<double> alpha) {
  graphics().setColor(love::Colorf(static_cast<float>(red.value), static_cast<float>(green.value),
                                   static_cast<float>(blue.value),
                                   static_cast<float>(alpha.value)));
}

// w_setBackgroundColor with three or four numbers
// (wrap_Graphics.cpp:2548-2572), as set_color binds love.graphics.setColor.
void set_background_color(NumberOrText<double> red, NumberOrText<double> green,
                          NumberOrText<double> blue, NumberOrText<double> alpha) {
  graphics().setBackgroundColor(
      love::Colorf(static_cast<float>(red.value), static_cast<float>(green.value),
                   static_cast<float>(blue.value), static_cast<float>(alpha.value)));
}

// The rectangle w_setScissor and w_intersectScissor read
// (wrap_Graphics.cpp:591-597 and 607-613): each side as a float, and no
// negative size.
love::FRect scissor_rect(double x, double y, double width, double height) {
  const love::FRect rect{
      .x = static_cast<float>(x),
      .y = static_cast<float>(y),
      .w = static_cast<float>(width),
      .h = static_cast<float>(height),
  };
  if (rect.w < 0 || rect.h < 0) {
    throw love::Exception("Can't set scissor with negative width and/or height.");
  }
  return rect;
}

// w_setScissor with a rectangle (wrap_Graphics.cpp:581-603).
void set_scissor(NumberOrText<double> x, NumberOrText<double> y, NumberOrText<double> width,
                 NumberOrText<double> height) {
  graphics().setScissor(scissor_rect(x.value, y.value, width.value, height.value));
}

// w_intersectScissor (wrap_Graphics.cpp:605-618): clip to where the
// scissor and the rectangle overlap.
void intersect_scissor(NumberOrText<double> x, NumberOrText<double> y, NumberOrText<double> width,
                       NumberOrText<double> height) {
  graphics().intersectScissor(scissor_rect(x.value, y.value, width.value, height.value));
}

// w_setScissor with no rectangle (wrap_Graphics.cpp:583-589): stop
// clipping.
void reset_scissor() { graphics().setScissor(); }

// w_push (wrap_Graphics.cpp:3931-3947): the transformation, or all the
// state when +stack+ names "all", which LÖVE checks before it pushes, and
// then +transform+ applied, when it is not nil.
void push(const std::optional<TextOrNumber> &stack, const love::math::Transform *transform) {
  Graphics::StackType stype = Graphics::STACK_TRANSFORM;
  if (stack.has_value() && !Graphics::getConstant(stack->c_str(), stype)) {
    raise_enum_error("graphics stack type", Graphics::getConstants(stype), *stack);
  }
  Graphics &instance = graphics();
  instance.push(stype);
  if (transform != nullptr) {
    instance.applyTransform(transform->getMatrix());
  }
}

// w_applyTransform with a Transform (wrap_Graphics.cpp:3992-3999, through
// luax_checkstandardtransform, wrap_SpriteBatch.h:33-64).
void apply_transform(const love::math::Transform *transform) {
  graphics().applyTransform(transform->getMatrix());
}

// w_applyTransform with numbers: the placement luax_checkstandardtransform
// builds from them.
void apply_placement(Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().applyTransform(placement_of(numbers));
}

// w_replaceTransform with a Transform (wrap_Graphics.cpp:4001-4008).
void replace_transform(const love::math::Transform *transform) {
  graphics().replaceTransform(transform->getMatrix());
}

// w_replaceTransform with numbers, as apply_placement.
void replace_placement(Rice::Array placement) {
  const Rice::Array numbers = std::move(placement);
  graphics().replaceTransform(placement_of(numbers));
}

// w_transformPoint (wrap_Graphics.cpp:4010-4019): the point through the
// current transformation, each coordinate read as a float and pushed as a
// lua_Number, a double.
Rice::Array transform_point(NumberOrText<double> x, NumberOrText<double> y) {
  const love::Vector2 p = graphics().transformPoint(
      love::Vector2(static_cast<float>(x.value), static_cast<float>(y.value)));
  Rice::Array results;
  results.push(static_cast<double>(p.x), false);
  results.push(static_cast<double>(p.y), false);
  return results;
}

// w_inverseTransformPoint (wrap_Graphics.cpp:4021-4030), as
// transform_point, through the inverse.
Rice::Array inverse_transform_point(NumberOrText<double> x, NumberOrText<double> y) {
  const love::Vector2 p = graphics().inverseTransformPoint(
      love::Vector2(static_cast<float>(x.value), static_cast<float>(y.value)));
  Rice::Array results;
  results.push(static_cast<double>(p.x), false);
  results.push(static_cast<double>(p.y), false);
  return results;
}

// w_setProjection with a Transform (wrap_Graphics.cpp:4032-4058).
void set_projection(const love::math::Transform *transform) {
  graphics().setProjection(transform->getMatrix());
}

// w_setProjection with a matrix layout's name or nil and the sixteen
// elements in one Array, read as luax_checkmatrix reads them.
void set_projection_matrix(const std::optional<TextOrNumber> &layout, Rice::Array elements) {
  const Rice::Array given = std::move(elements);
  const love::Matrix4 matrix = matrix_of(layout, given);
  graphics().setProjection(matrix);
}

// w_line (wrap_Graphics.cpp:3563-3610) with its coordinates in one Array,
// as Lota::Graphics.line passes them however they were given: LÖVE checks
// their count before it reads them, and reads each as a float.
void line(Rice::Array coordinates) {
  const Rice::Array list = std::move(coordinates);
  const std::vector<Rice::Object> given = elements(list);
  const auto args = static_cast<int>(given.size());
  if (args % 2 != 0) {
    throw love::Exception("Number of vertex components must be a multiple of two.");
  }
  if (args < 4) {
    throw love::Exception("Need at least two vertices to draw a line.");
  }
  Graphics &instance = graphics();
  const int numvertices = args / 2;
  const std::span<love::Vector2> coords(instance.getScratchBuffer<love::Vector2>(numvertices),
                                        static_cast<std::size_t>(numvertices));
  std::size_t component = 0;
  for (love::Vector2 &coord : coords) {
    coord.x = to_float(given.at(component));
    coord.y = to_float(given.at(component + 1));
    component += 2;
  }
  instance.polyline(coords.data(), numvertices);
}

// w_arc (wrap_Graphics.cpp:3726-3760): the arc mode is pie unless given,
// and the draw mode is checked before it. Its position, radius, angles,
// and optional count of points arrive in one Array, as Lota::Graphics.arc
// passes what follows the arc mode, and each is read as LÖVE reads it.
void arc(const TextOrNumber &drawstr, const std::optional<TextOrNumber> &arcstr,
         Rice::Array arguments) {
  const Rice::Array list = std::move(arguments);
  const std::vector<Rice::Object> given = elements(list);
  Graphics::DrawMode drawmode = Graphics::DRAW_LINE;
  if (!Graphics::getConstant(drawstr.c_str(), drawmode)) {
    raise_enum_error("draw mode", Graphics::getConstants(drawmode), drawstr);
  }
  Graphics::ArcMode arcmode = Graphics::ARC_PIE;
  if (arcstr.has_value() && !Graphics::getConstant(arcstr->c_str(), arcmode)) {
    raise_enum_error("arc mode", Graphics::getConstants(arcmode), *arcstr);
  }
  const float x = to_float(given.at(0));
  const float y = to_float(given.at(1));
  const float radius = to_float(given.at(2));
  const float angle1 = to_float(given.at(3));
  const float angle2 = to_float(given.at(4));
  constexpr std::size_t points_index = 5;
  Graphics &instance = graphics();
  if (given.size() <= points_index || given.at(points_index).is_nil()) {
    instance.arc(drawmode, arcmode, x, y, radius, angle1, angle2);
  } else {
    const int points = ruby::read<NumberOrText<int>>(given.at(points_index));
    instance.arc(drawmode, arcmode, x, y, radius, angle1, angle2, points);
  }
}

// w_points with its coordinates in one Array (wrap_Graphics.cpp:3511-3597),
// as Lota::Graphics.points passes them however they were given: LÖVE
// checks their count before it reads them, reads each as a float, and
// draws every point in the current color.
void points(Rice::Array coordinates) {
  const Rice::Array list = std::move(coordinates);
  const std::vector<Rice::Object> given = elements(list);
  if (given.size() % 2 != 0) {
    throw love::Exception("Number of vertex components must be a multiple of two");
  }
  Graphics &instance = graphics();
  const std::size_t numpositions = given.size() / 2;
  const std::span<love::Vector2> positions(
      instance.getScratchBuffer<love::Vector2>(static_cast<int>(numpositions)), numpositions);
  std::size_t component = 0;
  for (love::Vector2 &position : positions) {
    position.x = to_float(given.at(component));
    position.y = to_float(given.at(component + 1));
    component += 2;
  }
  instance.points(positions.data(), nullptr, numpositions);
}

// luax_optnumberclamped01 (common/runtime.h) of the number at +index+ of a
// point's Array, or 1.0 when it is nil or left out.
float clamped_color_component(const std::vector<Rice::Object> &row, std::size_t index) {
  if (index >= row.size() || row.at(index).is_nil()) {
    return 1.0F;
  }
  return std::clamp(to_float(row.at(index)), 0.0F, 1.0F);
}

// w_points with a table of tables (wrap_Graphics.cpp:3535-3572, 3594):
// each point an Array of x, y, and optionally the red, green, blue, and
// alpha it is drawn in, each 1.0 when left out.
void points_with_colors(Rice::Array rows) {
  constexpr std::size_t red_index = 2;
  constexpr std::size_t green_index = 3;
  constexpr std::size_t blue_index = 4;
  constexpr std::size_t alpha_index = 5;
  const Rice::Array list = std::move(rows);
  const std::vector<Rice::Object> given = elements(list);
  Graphics &instance = graphics();
  std::vector<love::Vector2> positions(given.size());
  std::vector<love::Colorf> colors(given.size());
  for (std::size_t i = 0; i < given.size(); ++i) {
    if (!ruby::is_array(given.at(i))) {
      ruby::raise_type_error("wrong argument type " + ruby::class_name(given.at(i)) +
                             " (expected Array)");
    }
    const std::vector<Rice::Object> row = elements(Rice::Array(given.at(i).value()));
    if (row.size() < 2) {
      ruby::raise_type_error("wrong argument type nil (expected Float)");
    }
    positions.at(i).x = to_float(row.at(0));
    positions.at(i).y = to_float(row.at(1));
    colors.at(i) = love::Colorf(
        clamped_color_component(row, red_index), clamped_color_component(row, green_index),
        clamped_color_component(row, blue_index), clamped_color_component(row, alpha_index));
  }
  instance.points(positions.data(), colors.data(), given.size());
}

// w_polygon with its coordinates in one Array (wrap_Graphics.cpp:3763-3809),
// as Lota::Graphics.polygon passes them however they were given: LÖVE
// checks the draw mode, then the count, reads each coordinate as a float,
// and closes the loop by repeating the first vertex.
void polygon(const TextOrNumber &str, Rice::Array coordinates) {
  const Rice::Array list = std::move(coordinates);
  const std::vector<Rice::Object> given = elements(list);
  Graphics::DrawMode mode = Graphics::DRAW_LINE;
  if (!Graphics::getConstant(str.c_str(), mode)) {
    raise_enum_error("draw mode", Graphics::getConstants(mode), str);
  }
  constexpr std::size_t least = 6;
  if (given.size() % 2 != 0) {
    throw love::Exception("Number of vertex components must be a multiple of two");
  }
  if (given.size() < least) {
    throw love::Exception("Need at least three vertices to draw a polygon");
  }
  Graphics &instance = graphics();
  const std::size_t numvertices = given.size() / 2;
  const std::span<love::Vector2> coords(
      instance.getScratchBuffer<love::Vector2>(static_cast<int>(numvertices + 1)), numvertices + 1);
  std::size_t component = 0;
  for (love::Vector2 &coord : coords.first(numvertices)) {
    coord.x = to_float(given.at(component));
    coord.y = to_float(given.at(component + 1));
    component += 2;
  }
  coords.back() = coords.front();
  instance.polygon(mode, coords.data(), numvertices + 1);
}

// SPDX-SnippetEnd

} // namespace

void define_graphics(const Rice::Module &native) {
  define_graphics_drawing(native);
  define_graphics_text(native);
  define_graphics_renderer(native);

  const Rice::Module graphics_module = Rice::define_module_under(native, "Graphics");

  Methods(graphics_module)
      .function("open", &open)
      .function("open?", &is_open)
      .function("set_gamma_correct", &set_gamma_correct, Rice::Arg("gamma_correct"))
      .function("set_low_power_preferred", &set_low_power_preferred, Rice::Arg("preferred"))
      .function("default_renderers", &default_renderers)
      .function("set_renderers", &set_renderers, Rice::Arg("names"))
      .function("push", &push, Rice::Arg("stack") = std::optional<TextOrNumber>(),
                Rice::Arg("transform") = static_cast<const love::math::Transform *>(nullptr))
      .function("apply_transform", &apply_transform, Rice::Arg("transform"))
      .function("apply_placement", &apply_placement, Rice::Arg("placement"))
      .function("replace_transform", &replace_transform, Rice::Arg("transform"))
      .function("replace_placement", &replace_placement, Rice::Arg("placement"))
      .function("transform_point", &transform_point, Rice::Arg("x"), Rice::Arg("y"))
      .function("inverse_transform_point", &inverse_transform_point, Rice::Arg("x"), Rice::Arg("y"))
      .function("set_projection", &set_projection, Rice::Arg("transform"))
      .function("set_projection_matrix", &set_projection_matrix, Rice::Arg("layout"),
                Rice::Arg("elements"))
      .function("clear", &clear, Rice::Arg("red"), Rice::Arg("green"), Rice::Arg("blue"),
                Rice::Arg("alpha"))
      .function("clear_buffers", &clear_buffers, Rice::Arg("arguments"))
      .function("clear_canvases", &clear_canvases, Rice::Arg("arguments"))
      .function("discard", &discard, Rice::Arg("arguments"))
      .function("set_blend_state", &set_blend_state, Rice::Arg("names"))
      .function("blend_state", &blend_state)
      .function("set_color", &set_color, Rice::Arg("red"), Rice::Arg("green"), Rice::Arg("blue"),
                Rice::Arg("alpha"))
      .function("line", &line, Rice::Arg("coordinates"))
      .function("points", &points, Rice::Arg("coordinates"))
      .function("points_with_colors", &points_with_colors, Rice::Arg("rows"))
      .function("polygon", &polygon, Rice::Arg("mode"), Rice::Arg("coordinates"))
      .function("set_background_color", &set_background_color, Rice::Arg("red"), Rice::Arg("green"),
                Rice::Arg("blue"), Rice::Arg("alpha"))
      .function("set_scissor", &set_scissor, Rice::Arg("x"), Rice::Arg("y"), Rice::Arg("width"),
                Rice::Arg("height"))
      .function("reset_scissor", &reset_scissor)
      .function("intersect_scissor", &intersect_scissor, Rice::Arg("x"), Rice::Arg("y"),
                Rice::Arg("width"), Rice::Arg("height"))
      .function("arc", &arc, Rice::Arg("drawstr"), Rice::Arg("arcstr"), Rice::Arg("arguments"));
}

} // namespace lota::native
