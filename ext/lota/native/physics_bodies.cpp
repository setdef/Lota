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
using physics_module::floats;
using physics_module::numbers;
using physics_module::objects;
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

// w_Body_getShapes, w_Body_getJoints, and w_Body_getContacts
// (wrap_Body.cpp:621-652): each as an Array.
Rice::Array body_shapes(const Body &body) {
  check(body);
  return objects(body.getShapes());
}

Rice::Array body_joints(const Body &body) {
  check(body);
  return objects(body.getJoints());
}

Rice::Array body_contacts(const Body &body) {
  check(body);
  const auto &contacts = body.getContacts();
  Rice::Array results = ruby::array_with_room(contacts.size());
  for (const auto &contact : contacts) {
    results.push(contact.get(), false);
  }
  return results;
}

// w_Body_getMassData (wrap_Body.cpp:158-163).
Rice::Array body_mass_data(Body &body) {
  check(body);
  float x = 0;
  float y = 0;
  float mass = 0;
  float inertia = 0;
  body.getMassData(x, y, mass, inertia);
  return floats({x, y, mass, inertia});
}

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

// w_Body_setTransform (wrap_Body.cpp:292-303): the position, then the
// angle, each set as LÖVE sets it, from an Array of the three numbers.
void body_set_transform(Body &body, Rice::Array transform_given) {
  const Rice::Array transform = std::move(transform_given);
  check(body);
  const auto [x, y, angle] = take<3>(numbers(transform), 0);
  body.setPosition(x, y);
  body.setAngle(angle);
}

// w_Body_applyForce and w_Body_applyLinearImpulse (wrap_Body.cpp:248-274
// and 202-228): at the center of mass, waking the Body unless +rest+ is
// false, or at a point, with +rest+ the point and that flag. The count of
// LÖVE's arguments chooses, as lua_gettop does.
template <typename AtCenter, typename AtPoint>
void apply(Body &body, const Rice::Array &arguments, AtCenter at_center, AtPoint at_point) {
  check(body);
  const std::vector<Rice::Object> rest = ruby::elements(arguments);
  const std::size_t nargs = 3 + rest.size();
  const auto is_boolean = [&rest](std::size_t index) {
    return index < rest.size() && ruby::is_boolean(rest.at(index));
  };
  // luax_optboolean (src/common/runtime.cpp:270-275): true unless the
  // argument is true or false.
  const auto flag = [&rest, &is_boolean](std::size_t index) {
    return is_boolean(index) ? ruby::is_true(rest.at(index)) : true;
  };
  if (nargs <= 3 || (nargs == 4 && is_boolean(0))) {
    at_center(flag(0));
  } else if (constexpr std::size_t with_point = 5; nargs >= with_point) {
    const double rx = ruby::read<NumberOrText<double>>(rest.at(0));
    const double ry = ruby::read<NumberOrText<double>>(rest.at(1));
    at_point(static_cast<float>(rx), static_cast<float>(ry), flag(2));
  } else {
    throw love::Exception("Wrong number of parameters.");
  }
}

void apply_force(Body &body, NumberOrText<double> fx, NumberOrText<double> fy,
                 Rice::Array rest_given) {
  const Rice::Array rest = std::move(rest_given);
  const auto x = static_cast<float>(fx.value);
  const auto y = static_cast<float>(fy.value);
  apply(
      body, rest, [&](bool awake) { body.applyForce(x, y, awake); },
      [&](float rx, float ry, bool awake) { body.applyForce(x, y, rx, ry, awake); });
}

void apply_linear_impulse(Body &body, NumberOrText<double> jx, NumberOrText<double> jy,
                          Rice::Array rest_given) {
  const Rice::Array rest = std::move(rest_given);
  const auto x = static_cast<float>(jx.value);
  const auto y = static_cast<float>(jy.value);
  apply(
      body, rest, [&](bool awake) { body.applyLinearImpulse(x, y, awake); },
      [&](float rx, float ry, bool awake) { body.applyLinearImpulse(x, y, rx, ry, awake); });
}

// SPDX-SnippetEnd

} // namespace

void define_physics_bodies(const Rice::Module &native) {
  // Their other methods are generated (ext/lota/native/generated/physics*.cpp).
  Methods(define_engine_class<Body>(native, "Body"))
      .method("shapes", &body_shapes)
      .method("joints", &body_joints)
      .method("contacts", &body_contacts)
      .method("mass_data", &body_mass_data)
      .method("world_points", &world_points, Rice::Arg("coordinates"))
      .method("local_points", &local_points, Rice::Arg("coordinates"))
      .method("set_user_data", &body_set_user_data, Rice::Arg("value"))
      .method("user_data", &body_user_data)
      .method("set_transform", &body_set_transform, Rice::Arg("transform"))
      .method("apply_force", &apply_force, Rice::Arg("fx"), Rice::Arg("fy"), Rice::Arg("rest"))
      .method("apply_linear_impulse", &apply_linear_impulse, Rice::Arg("jx"), Rice::Arg("jy"),
              Rice::Arg("rest"));
}

} // namespace lota::native
