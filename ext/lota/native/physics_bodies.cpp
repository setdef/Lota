// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.physics' Bodies.

#include "native/binding.hpp"
#include "native/physics_module.hpp"
#include "native/ruby.hpp"

#include "common/Exception.h"
#include "physics/box2d/Body.h"

#include <cstddef>
#include <utility>
#include <vector>

namespace lota::native {

namespace box2d = love::physics::box2d;
using box2d::Body;
using physics_module::check;
using physics_module::reference_to;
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

// w_Body_getWorldPoints and w_Body_getLocalPoints (wrap_Body.cpp:448-453
// and 483-488), through Body::getWorldPoints and getLocalPoints: each pair
// of numbers transformed. LÖVE asks for at least two (luax_assert_argc,
// runtime.cpp:389-395), reads each pair as floats, and returns as many
// values as it was given, with an odd one out first, as it was: it stays
// on the stack below the pairs Body.cpp:322-342 and 360-380 push, and is
// never read as a number.
Rice::Array points(Body &body, const Rice::Array &coordinates,
                   void (Body::*transform)(std::vector<float> &)) {
  check(body);
  const std::vector<Rice::Object> given = ruby::elements(coordinates);
  if (given.size() < 2) {
    throw love::Exception("Incorrect number of arguments. Got [%d], expected at least [%d]",
                          static_cast<int>(given.size()), 2);
  }
  const std::size_t paired = given.size() - (given.size() % 2);
  std::vector<float> coords;
  coords.reserve(paired);
  for (std::size_t i = 0; i < paired; i++) {
    coords.push_back(static_cast<float>(ruby::read<NumberOrText<double>>(given.at(i))));
  }
  (body.*transform)(coords);
  Rice::Array results = ruby::array_with_room(given.size());
  if (paired < given.size()) {
    results.push(given.back(), false);
  }
  for (const float value : coords) {
    results.push(static_cast<double>(value), false);
  }
  return results;
}

Rice::Array world_points(Body &body, Rice::Array coordinates_given) {
  const Rice::Array coordinates = std::move(coordinates_given);
  return points(body, coordinates, &Body::getWorldPoints);
}

Rice::Array local_points(Body &body, Rice::Array coordinates_given) {
  const Rice::Array coordinates = std::move(coordinates_given);
  return points(body, coordinates, &Body::getLocalPoints);
}

// w_Body_setUserData and w_Body_getUserData (wrap_Body.cpp:668-680), and
// the same for Shape (wrap_Shape.cpp:284-300) and Joint
// (wrap_Joint.cpp:140-152): any Ruby value, held as Reference.h's
// Reference.
void body_set_user_data(Body &body, Rice::Object value_given) {
  const Rice::Object value = std::move(value_given);
  check(body);
  body.setUserData(reference_to(value));
}

Rice::Object body_user_data(const Body &body) {
  check(body);
  return value_of(body.getUserData());
}

// SPDX-SnippetEnd

} // namespace

void define_physics_bodies(const Rice::Module &native) {
  // Their other methods are generated (ext/lota/native/generated/physics*.cpp).
  Methods(define_engine_class<Body>(native, "Body"))
      .method("world_points", &world_points, Rice::Arg("coordinates"))
      .method("local_points", &local_points, Rice::Arg("coordinates"))
      .method("set_user_data", &body_set_user_data, Rice::Arg("value"))
      .method("user_data", &body_user_data);
}

} // namespace lota::native
