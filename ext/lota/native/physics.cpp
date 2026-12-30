// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/physics.hpp"
#include "native/binding.hpp"
#include "native/physics_module.hpp"
#include "native/ruby.hpp"

#include "common/Exception.h"
#include "common/Module.h"
#include "physics/box2d/Body.h"
#include "physics/box2d/CircleShape.h"
#include "physics/box2d/EdgeShape.h"
#include "physics/box2d/FrictionJoint.h"
#include "physics/box2d/Physics.h"
#include "physics/box2d/PolygonShape.h"
#include "physics/box2d/PrismaticJoint.h"
#include "physics/box2d/RevoluteJoint.h"
#include "physics/box2d/Shape.h"
#include "physics/box2d/WeldJoint.h"
#include "physics/box2d/WheelJoint.h"
#include "physics/box2d/World.h"

#include <array>
#include <cstddef>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace lota::native {

namespace box2d = love::physics::box2d;
using box2d::Body;
using box2d::Physics;
using box2d::Shape;
using physics_module::argument;
using physics_module::check;
using physics_module::floats;
using physics_module::numbers;
using physics_module::present;
using physics_module::take;

namespace {

// The physics module, as LÖVE's instance() macro reaches it
// (wrap_Physics.cpp:51), or an error where LÖVE would find none.
Physics *physics() {
  auto *instance = love::Module::getInstance<Physics>(love::Module::M_PHYSICS);
  if (instance == nullptr) {
    throw love::Exception("Lota::Physics is not open.");
  }
  return instance;
}

// luaopen_love_physics (wrap_Physics.cpp:945-963) creates the module once;
// it then lives as long as the process, as LÖVE's lives until the game
// quits.
void open() { open_module<Physics, Physics>(love::Module::M_PHYSICS); }

bool is_open() { return love::Module::getInstance<Physics>(love::Module::M_PHYSICS) != nullptr; }

// The argument at +index+ of +values+ as a float, read as
// luaL_checknumber reads it, so nil or none is refused.
float number_at(const std::vector<Rice::Object> &values, std::size_t index) {
  return static_cast<float>(ruby::read<NumberOrText<double>>(argument(values, index)));
}

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below (vendor/love/src/modules/physics/
// box2d), and changed to take its arguments from Rice instead of a
// lua_State; where a wrap function called a method Lota's physics patch
// changed, the port calls the method as the patch leaves it.

// The Body a shape's factory reads first, checked as luax_checkbody
// checks it (wrap_Body.cpp:32-38), or none for the deprecated forms
// without one, which luax_optbodyforshape allows (wrap_Physics.cpp:
// 298-305): the shape then belongs to no Body, and Ruby holds its only
// reference (Shape.cpp:62-68). Lota::Physics's Ruby chooses the form, as
// luax_optbodyforshape does, and prints its notice.
void check_optional(Body *body) {
  if (body != nullptr) {
    check(*body);
  }
}

// w_newCircleShape (wrap_Physics.cpp:307-336), which checks the Body
// before it chooses its form by how many numbers follow: a radius alone,
// at the Body's origin, or a position and a radius.
box2d::CircleShape *new_circle_shape(Body *body, Rice::Array arguments_given) {
  const Rice::Array arguments = std::move(arguments_given);
  check_optional(body);
  const std::vector<Rice::Object> a = ruby::elements(arguments);
  if (a.size() == 1) {
    return physics()->newCircleShape(body, 0, 0, number_at(a, 0));
  }
  if (a.size() == 3) {
    return physics()->newCircleShape(body, number_at(a, 0), number_at(a, 1), number_at(a, 2));
  }
  throw love::Exception("Incorrect number of parameters");
}

// w_newRectangleShape (wrap_Physics.cpp:338-370), which checks the Body
// before it chooses its form by how many numbers follow: a size alone,
// at the Body's origin, or a position and a size, and an angle that is 0
// when nil or none (luaL_optnumber).
box2d::PolygonShape *new_rectangle_shape(Body *body, Rice::Array arguments_given) {
  const Rice::Array arguments = std::move(arguments_given);
  check_optional(body);
  const std::vector<Rice::Object> a = ruby::elements(arguments);
  constexpr std::size_t with_angle = 5;
  if (a.size() == 2) {
    return physics()->newRectangleShape(body, 0, 0, number_at(a, 0), number_at(a, 1), 0);
  }
  if (a.size() == 4 || a.size() == with_angle) {
    const float x = number_at(a, 0);
    const float y = number_at(a, 1);
    const float w = number_at(a, 2);
    const float h = number_at(a, 3);
    const float angle = ruby::is_nil(argument(a, 4)) ? 0 : number_at(a, 4);
    return physics()->newRectangleShape(body, x, y, w, h, angle);
  }
  throw love::Exception("Incorrect number of parameters");
}

// w_newEdgeShape (wrap_Physics.cpp:372-397): the edge's two points, and
// its previous and next vertex unless the fifth number is nil or none
// (lua_isnoneornil); LÖVE reads nothing past the eighth.
box2d::EdgeShape *new_edge_shape(Body *body, Rice::Array coordinates_given) {
  const Rice::Array coordinates = std::move(coordinates_given);
  check_optional(body);
  const std::vector<Rice::Object> c = ruby::elements(coordinates);
  const float x1 = number_at(c, 0);
  const float y1 = number_at(c, 1);
  const float x2 = number_at(c, 2);
  const float y2 = number_at(c, 3);
  if (ruby::is_nil(argument(c, 4))) {
    return physics()->newEdgeShape(body, x1, y1, x2, y2);
  }
  const float prevx = number_at(c, 4);
  const float prevy = number_at(c, 5);
  const float nextx = number_at(c, 6);
  const float nexty = number_at(c, 7);
  return physics()->newEdgeShape(body, x1, y1, x2, y2, prevx, prevy, nextx, nexty);
}

// w_newFixture (wrap_Physics.cpp:282-296), deprecated, whose notice
// Lota::Physics::Fixture.new prints: a copy of +shape+, a Shape on no
// Body, attached to +body+ at +density+ (Physics::newAttachedShape,
// Physics.cpp:133-163), which refuses a Shape that is part of the World.
// A destroyed Shape is not part of the World either, but it has no
// b2Shape left to copy, which LÖVE reads anyway, through a null pointer
// (doc/contributors/upstream/020.md), so Lota refuses it first, as the
// Shape's own methods do (Shape::throwIfShapeNotValid, Shape.cpp:171-175).
Shape *new_fixture(Body *body, Shape *shape, NumberOrText<double> density) {
  check(body);
  if (!present(shape)->isShapeValid()) {
    throw love::Exception("Cannot call this method on a destroyed Shape.");
  }
  return physics()->newAttachedShape(body, shape, static_cast<float>(density.value));
}

// The joints' factories (wrap_Physics.cpp:492-775), each with its numbers
// as LÖVE reads them for the form Lota::Physics's joint classes choose by
// how many there are, as LÖVE chooses by lua_gettop.
// The anchors of a revolute, friction, or weld joint: xA, yA, and xB, yB,
// which are A's when only two numbers are given.
std::array<float, 4> anchors_of(const std::vector<double> &a) {
  if (a.size() >= 4) {
    return take<4>(a, 0);
  }
  const auto [x, y] = take<2>(a, 0);
  return {x, y, x, y};
}

box2d::RevoluteJoint *new_revolute_joint(Body *body1, Body *body2, Rice::Array anchors_given,
                                         bool collide_connected,
                                         std::optional<NumberOrText<double>> reference_angle) {
  const Rice::Array anchors = std::move(anchors_given);
  check(body1);
  check(body2);
  const auto [xA, yA, xB, yB] = anchors_of(numbers(anchors));
  if (reference_angle.has_value()) {
    return physics()->newRevoluteJoint(body1, body2, xA, yA, xB, yB, collide_connected,
                                       static_cast<float>(reference_angle->value));
  }
  return physics()->newRevoluteJoint(body1, body2, xA, yA, xB, yB, collide_connected);
}

box2d::FrictionJoint *new_friction_joint(Body *body1, Body *body2, Rice::Array anchors_given,
                                         bool collide_connected) {
  const Rice::Array anchors = std::move(anchors_given);
  check(body1);
  check(body2);
  const auto [xA, yA, xB, yB] = anchors_of(numbers(anchors));
  return physics()->newFrictionJoint(body1, body2, xA, yA, xB, yB, collide_connected);
}

box2d::WeldJoint *new_weld_joint(Body *body1, Body *body2, Rice::Array anchors_given,
                                 bool collide_connected,
                                 std::optional<NumberOrText<double>> reference_angle) {
  const Rice::Array anchors = std::move(anchors_given);
  check(body1);
  check(body2);
  const auto [xA, yA, xB, yB] = anchors_of(numbers(anchors));
  if (reference_angle.has_value()) {
    return physics()->newWeldJoint(body1, body2, xA, yA, xB, yB, collide_connected,
                                   static_cast<float>(reference_angle->value));
  }
  return physics()->newWeldJoint(body1, body2, xA, yA, xB, yB, collide_connected);
}

// The anchors and axis of a prismatic or wheel joint: xA, yA, xB, yB, ax,
// ay, with B's anchor A's when only four numbers are given.
std::array<float, 6> axis_anchors_of(const std::vector<double> &a) {
  constexpr std::size_t both_anchors = 6;
  if (a.size() >= both_anchors) {
    return take<both_anchors>(a, 0);
  }
  const auto [x, y, ax, ay] = take<4>(a, 0);
  return {x, y, x, y, ax, ay};
}

box2d::PrismaticJoint *new_prismatic_joint(Body *body1, Body *body2, Rice::Array anchors_given,
                                           bool collide_connected,
                                           std::optional<NumberOrText<double>> reference_angle) {
  const Rice::Array anchors = std::move(anchors_given);
  check(body1);
  check(body2);
  const auto [xA, yA, xB, yB, ax, ay] = axis_anchors_of(numbers(anchors));
  if (reference_angle.has_value()) {
    return physics()->newPrismaticJoint(body1, body2, xA, yA, xB, yB, ax, ay, collide_connected,
                                        static_cast<float>(reference_angle->value));
  }
  return physics()->newPrismaticJoint(body1, body2, xA, yA, xB, yB, ax, ay, collide_connected);
}

box2d::WheelJoint *new_wheel_joint(Body *body1, Body *body2, Rice::Array anchors_given,
                                   bool collide_connected) {
  const Rice::Array anchors = std::move(anchors_given);
  check(body1);
  check(body2);
  const auto [xA, yA, xB, yB, ax, ay] = axis_anchors_of(numbers(anchors));
  return physics()->newWheelJoint(body1, body2, xA, yA, xB, yB, ax, ay, collide_connected);
}

// w_getDistance (wrap_Physics.cpp:777-780), through Physics::getDistance:
// the distance between the Shapes and the two closest points.
Rice::Array distance(Shape *shape_a, Shape *shape_b) {
  float x1 = 0;
  float y1 = 0;
  float x2 = 0;
  float y2 = 0;
  const float distance = physics()->getDistance(present(shape_a), present(shape_b), x1, y1, x2, y2);
  return floats({distance, x1, y1, x2, y2});
}

// SPDX-SnippetEnd

} // namespace

void define_physics(const Rice::Module &native) {
  // World comes first, as the classes in it do after it.
  define_physics_world(native);
  define_physics_bodies(native);
  define_physics_shapes(native);
  define_physics_joints(native);

  const Rice::Return owned = Rice::Return().takeOwnership();
  Methods(Rice::define_module_under(native, "Physics"))
      .function("open", &open)
      .function("open?", &is_open)
      .function("new_circle_shape", &new_circle_shape, Rice::Arg("body"), Rice::Arg("arguments"),
                owned)
      .function("new_rectangle_shape", &new_rectangle_shape, Rice::Arg("body"),
                Rice::Arg("arguments"), owned)
      .function("new_edge_shape", &new_edge_shape, Rice::Arg("body"), Rice::Arg("coordinates"),
                owned)
      .function("new_fixture", &new_fixture, Rice::Arg("body"), Rice::Arg("shape"),
                Rice::Arg("density"), owned)
      .function("new_revolute_joint", &new_revolute_joint, Rice::Arg("body1"), Rice::Arg("body2"),
                Rice::Arg("anchors"), Rice::Arg("collide_connected"),
                Rice::Arg("reference_angle") = std::optional<NumberOrText<double>>(), owned)
      .function("new_friction_joint", &new_friction_joint, Rice::Arg("body1"), Rice::Arg("body2"),
                Rice::Arg("anchors"), Rice::Arg("collide_connected"), owned)
      .function("new_weld_joint", &new_weld_joint, Rice::Arg("body1"), Rice::Arg("body2"),
                Rice::Arg("anchors"), Rice::Arg("collide_connected"),
                Rice::Arg("reference_angle") = std::optional<NumberOrText<double>>(), owned)
      .function("new_prismatic_joint", &new_prismatic_joint, Rice::Arg("body1"), Rice::Arg("body2"),
                Rice::Arg("anchors"), Rice::Arg("collide_connected"),
                Rice::Arg("reference_angle") = std::optional<NumberOrText<double>>(), owned)
      .function("new_wheel_joint", &new_wheel_joint, Rice::Arg("body1"), Rice::Arg("body2"),
                Rice::Arg("anchors"), Rice::Arg("collide_connected"), owned)
      .function("distance", &distance, Rice::Arg("shape_a"), Rice::Arg("shape_b"));
}

} // namespace lota::native
