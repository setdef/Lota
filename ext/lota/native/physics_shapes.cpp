// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.physics' Shapes, of every kind.

#include "native/binding.hpp"
#include "native/physics_module.hpp"
#include "native/ruby.hpp"

#include "box2d/b2_math.h"
#include "physics/box2d/ChainShape.h"
#include "physics/box2d/CircleShape.h"
#include "physics/box2d/EdgeShape.h"
#include "physics/box2d/Physics.h"
#include "physics/box2d/PolygonShape.h"
#include "physics/box2d/Shape.h"

#include <array>
#include <cstddef>
#include <span>
#include <utility>
#include <vector>

namespace lota::native {

namespace box2d = love::physics::box2d;
using box2d::Physics;
using box2d::Shape;
using physics_module::argument;
using physics_module::floats;
using physics_module::numbers;
using physics_module::reference_to;
using physics_module::take;
using physics_module::value_of;

namespace {

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below (vendor/love/src/modules/physics/
// box2d), and changed to take its arguments from Rice instead of a
// lua_State; where a wrap function called a method Lota's physics patch
// changed, the port calls the method as the patch leaves it.

void shape_set_user_data(Shape &shape, Rice::Object value_given) {
  const Rice::Object value = std::move(value_given);
  shape.setUserData(reference_to(value));
}

Rice::Object shape_user_data(const Shape &shape) { return value_of(shape.getUserData()); }

// w_Shape_setCategory, getCategory, setMask, and getMask
// (wrap_Shape.cpp:248-282): categories counting from 1, read from the
// Array of every argument, or the Array that is the first.
std::vector<int> bit_list(const Rice::Array &given) {
  std::vector<Rice::Object> values = ruby::elements(given);
  if (!values.empty() && ruby::is_array(values.front())) {
    values = ruby::elements(Rice::Array(values.front().value()));
  }
  std::vector<int> list;
  list.reserve(values.size());
  for (const Rice::Object &value : values) {
    list.push_back(ruby::read<NumberOrText<int>>(value));
  }
  return list;
}

Rice::Array integers(const std::vector<int> &values) {
  Rice::Array results = ruby::array_with_room(values.size());
  for (const int value : values) {
    results.push(value, false);
  }
  return results;
}

void set_category(Shape &shape, Rice::Array categories_given) {
  const Rice::Array categories = std::move(categories_given);
  shape.setCategory(bit_list(categories));
}

Rice::Array category(Shape &shape) { return integers(shape.getCategory()); }

void set_mask(Shape &shape, Rice::Array masks_given) {
  const Rice::Array masks = std::move(masks_given);
  shape.setMask(bit_list(masks));
}

Rice::Array mask(Shape &shape) { return integers(shape.getMask()); }

// w_Shape_computeAABB, getBoundingBox, computeMass, and getMassData
// (wrap_Shape.cpp:208-318), through the Shape's methods as the patch
// leaves them; a child counts from 1.
Rice::Array compute_aabb(const Shape &shape, NumberOrText<double> x, NumberOrText<double> y,
                         NumberOrText<double> r, NumberOrText<int> child_index) {
  float lx = 0;
  float ly = 0;
  float ux = 0;
  float uy = 0;
  shape.computeAABB(static_cast<float>(x.value), static_cast<float>(y.value),
                    static_cast<float>(r.value), child_index.value, lx, ly, ux, uy);
  return floats({lx, ly, ux, uy});
}

Rice::Array bounding_box(const Shape &shape, NumberOrText<int> child_index) {
  float lx = 0;
  float ly = 0;
  float ux = 0;
  float uy = 0;
  shape.getBoundingBox(child_index.value, lx, ly, ux, uy);
  return floats({lx, ly, ux, uy});
}

Rice::Array compute_mass(const Shape &shape, NumberOrText<double> density) {
  float x = 0;
  float y = 0;
  float mass = 0;
  float inertia = 0;
  shape.computeMass(static_cast<float>(density.value), x, y, mass, inertia);
  return floats({x, y, mass, inertia});
}

Rice::Array shape_mass_data(const Shape &shape) {
  float x = 0;
  float y = 0;
  float mass = 0;
  float inertia = 0;
  shape.getMassData(x, y, mass, inertia);
  return floats({x, y, mass, inertia});
}

// A child index read with luaL_optinteger, for which nil is 1.
int optional_child(const Rice::Object &value) {
  return ruby::is_nil(value) ? 1 : ruby::read<NumberOrText<int>>(value);
}

// w_Shape_rayCast (wrap_Shape.cpp:199-206), through Shape::rayCast: the
// ray's two points and how far along it to look, then a child (from 1),
// or the Shape's position and angle and then a child, as LÖVE chooses by
// whether its seventh argument is given and not nil (Shape.cpp:408). The
// hit's normal and fraction, or none, as an empty Array.
Rice::Array shape_ray_cast(const Shape &shape, Rice::Array ray_given, Rice::Array rest_given) {
  const Rice::Array ray = std::move(ray_given);
  const Rice::Array rest = std::move(rest_given);
  const std::vector<double> r = numbers(ray);
  const std::vector<Rice::Object> more = ruby::elements(rest);
  const auto [p1x, p1y, p2x, p2y] = take<4>(r, 0);
  const auto max_fraction = static_cast<float>(r.at(4));
  float xn = 0;
  float yn = 0;
  float fraction = 0;
  bool hit = false;
  if (ruby::is_nil(argument(more, 1))) {
    const int child = optional_child(argument(more, 0));
    hit = shape.rayCast(p1x, p1y, p2x, p2y, max_fraction, nullptr, child, xn, yn, fraction);
  } else {
    std::array<float, 3> transform{};
    for (std::size_t i = 0; i < transform.size(); i++) {
      transform.at(i) = static_cast<float>(ruby::read<NumberOrText<double>>(argument(more, i)));
    }
    const int child = optional_child(argument(more, 3));
    hit =
        shape.rayCast(p1x, p1y, p2x, p2y, max_fraction, transform.data(), child, xn, yn, fraction);
  }
  return hit ? floats({xn, yn, fraction}) : Rice::Array();
}

// w_PolygonShape_getPoints and w_EdgeShape_getPoints
// (wrap_PolygonShape.cpp:35-42, wrap_EdgeShape.cpp:73-80), through
// PolygonShape::getPoints and EdgeShape::getPoints as Lota's physics patch
// leaves them: each vertex's x and y, in pixels.
Rice::Array polygon_points(box2d::PolygonShape &shape) {
  const auto &points = shape.getPoints();
  Rice::Array results = ruby::array_with_room(points.size());
  for (const float value : points) {
    results.push(static_cast<double>(value), false);
  }
  return results;
}

Rice::Array edge_points(box2d::EdgeShape &shape) {
  float x1 = 0;
  float y1 = 0;
  float x2 = 0;
  float y2 = 0;
  shape.getPoints(x1, y1, x2, y2);
  return floats({x1, y1, x2, y2});
}

// w_ChainShape_getPoints (wrap_ChainShape.cpp:107-122): each of the
// chain's vertices, scaled up to pixels. LÖVE first checks that Lua's
// stack holds twice as many values as there are vertices, which an Array
// does not need.
Rice::Array chain_points(const box2d::ChainShape &shape) {
  const b2Vec2 *verts = shape.getPoints();
  const int count = shape.getVertexCount();
  Rice::Array results = ruby::array_with_room(2 * static_cast<std::size_t>(count));
  for (const b2Vec2 &vertex : std::span<const b2Vec2>(verts, static_cast<std::size_t>(count))) {
    const b2Vec2 v = Physics::scaleUp(vertex);
    results.push(static_cast<double>(v.x), false);
    results.push(static_cast<double>(v.y), false);
  }
  return results;
}

// SPDX-SnippetEnd

} // namespace

void define_physics_shapes(const Rice::Module &native) {
  // Their other methods are generated (ext/lota/native/generated/physics*.cpp).
  Methods(define_engine_class<Shape>(native, "Shape"))
      .method("set_category", &set_category, Rice::Arg("categories"))
      .method("category", &category)
      .method("set_mask", &set_mask, Rice::Arg("masks"))
      .method("mask", &mask)
      .method("compute_aabb", &compute_aabb, Rice::Arg("x"), Rice::Arg("y"), Rice::Arg("r"),
              Rice::Arg("child_index") = NumberOrText<int>{1})
      .method("bounding_box", &bounding_box, Rice::Arg("child_index") = NumberOrText<int>{1})
      .method("compute_mass", &compute_mass, Rice::Arg("density"))
      .method("mass_data", &shape_mass_data)
      .method("ray_cast", &shape_ray_cast, Rice::Arg("ray"), Rice::Arg("rest"))
      .method("set_user_data", &shape_set_user_data, Rice::Arg("value"))
      .method("user_data", &shape_user_data);
  define_engine_class<box2d::CircleShape, Shape>(native, "CircleShape");
  Methods(define_engine_class<box2d::PolygonShape, Shape>(native, "PolygonShape"))
      .method("points", &polygon_points);
  Methods(define_engine_class<box2d::EdgeShape, Shape>(native, "EdgeShape"))
      .method("points", &edge_points);
  Methods(define_engine_class<box2d::ChainShape, Shape>(native, "ChainShape"))
      .method("points", &chain_points);
}

} // namespace lota::native
