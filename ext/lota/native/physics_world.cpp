// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.physics' World: its step, callbacks, queries, and lists.

#include "native/binding.hpp"
#include "native/physics_module.hpp"
#include "native/ruby.hpp"

#include "common/Exception.h"
#include "common/int.h"
#include "physics/box2d/Contact.h"
#include "physics/box2d/Reference.h"
#include "physics/box2d/Shape.h"
#include "physics/box2d/World.h"

#include <array>
#include <cstddef>
#include <memory>
#include <optional>
#include <span>
#include <utility>
#include <vector>

namespace lota::native {

namespace box2d = love::physics::box2d;
using box2d::Contact;
using box2d::Shape;
using box2d::World;
using physics_module::check;
using physics_module::floats;
using physics_module::objects;

namespace {

// The category bits of every category, which LÖVE's queries and rays look
// for when given none (wrap_World.cpp, luaL_optinteger(L, 5, 0xFFFF)).
constexpr love::uint16 every_category = 0xFFFF;

// A Ruby callable a World calls back for its contacts, where LÖVE keeps a
// Lua function in a Reference (ext/lota/engine/physics.patch,
// Reference.h): one of World:setCallbacks's four, or the function
// World:setContactFilter takes. It holds two values: the callable the game
// set, which World:getCallbacks and getContactFilter give back exactly, and
// the Proc Lota::Physics::World made to call it, which wraps the engine's
// objects in Lota's classes and passes the callable only the arguments it
// declares (doc/contributors/design/game.md). Both are roots of Ruby's garbage
// collector while the World holds this, as a Lua reference keeps its function
// in the registry: the World deletes it when another replaces it, and lets it
// go (unref) when the World is destroyed, as LÖVE does (World::destroy).
class RubyCallback {
public:
  // +pair+ holds the callable, then the Proc that calls it.
  explicit RubyCallback(const std::vector<Rice::Object> &pair)
      : callable_(pair.at(0)), call_(pair.at(1)) {}

  [[nodiscard]] Rice::Object callable() const { return callable_.value(); }

  void clear() {
    callable_.clear();
    call_.clear();
  }

  // Calls the Proc with +arguments+ and returns what it returns. The Proc
  // is copied to the stack first, where Ruby's collector sees it, because a
  // callback that sets the World's callbacks deletes this object while Ruby
  // runs it. A Ruby error goes on through the engine, out of World#update,
  // as a Lua error goes through it out of World:update.
  [[nodiscard]] Rice::Object call(const Rice::Array &arguments) const {
    Rice::Object call = call_.value();
    return call.vcall("call", arguments);
  }

private:
  ruby::Root callable_;
  ruby::Root call_;
};

class RubyContactFunction final : public box2d::ContactFunction {
public:
  explicit RubyContactFunction(const std::vector<Rice::Object> &pair) : callback_(pair) {}

  void unref() override { callback_.clear(); }

  [[nodiscard]] Rice::Object callable() const { return callback_.callable(); }

  // The two Shapes, the Contact, and each contact point's normal and
  // tangent impulse, as World::ContactCallback::process gives them.
  void call(Shape *a, Shape *b, Contact *contact, const float *impulses, int count) override {
    constexpr std::size_t contact_arguments = 3;
    Rice::Array arguments =
        ruby::array_with_room(contact_arguments + static_cast<std::size_t>(count));
    arguments.push(a, false);
    arguments.push(b, false);
    arguments.push(contact, false);
    for (const float impulse : std::span<const float>(impulses, static_cast<std::size_t>(count))) {
      arguments.push(static_cast<double>(impulse), false);
    }
    static_cast<void>(callback_.call(arguments));
  }

private:
  RubyCallback callback_;
};

class RubyContactFilter final : public box2d::ContactFilterFunction {
public:
  explicit RubyContactFilter(const std::vector<Rice::Object> &pair) : callback_(pair) {}

  void unref() override { callback_.clear(); }

  [[nodiscard]] Rice::Object callable() const { return callback_.callable(); }

  // Whether the two Shapes collide: Ruby's truth, which is Lua's
  // (luax_toboolean).
  bool call(Shape *a, Shape *b) override {
    Rice::Array arguments;
    arguments.push(a, false);
    arguments.push(b, false);
    return ruby::truthy(callback_.call(arguments));
  }

private:
  RubyCallback callback_;
};

// The callable the game set that +function+, which Lota made, holds, or
// nil when there is none.
template <typename Function, typename Engine> Rice::Object callable_of(const Engine *function) {
  const auto *ruby = dynamic_cast<const Function *>(function);
  return (ruby == nullptr) ? ruby::nil() : ruby->callable();
}

// A new Function of +given+, nil or the callable and the Proc that calls
// it, as Lota::Physics::World passes them, for the World that takes it.
template <typename Function> std::unique_ptr<Function> function_of(const Rice::Object &given) {
  if (given.is_nil()) {
    return nullptr;
  }
  return std::make_unique<Function>(ruby::elements(Rice::Array(given.value())));
}

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below (vendor/love/src/modules/physics/
// box2d), and changed to take its arguments from Rice instead of a
// lua_State; where a wrap function called a method Lota's physics patch
// changed, the port calls the method as the patch leaves it.

// w_World_update (wrap_World.cpp:38-56): one step of +dt+ seconds, with
// Box2D 2.3's eight velocity and three position iterations unless both are
// given. LÖVE first points the World's callbacks at the calling Lua thread
// (World::setCallbacksL), which Ruby has no need of. A Ruby error a contact
// callback raises leaves the step where it is raised, as a Lua error does,
// and Rice raises it again here.
void world_update(World &world, NumberOrText<double> dt,
                  std::optional<NumberOrText<int>> velocityiterations,
                  std::optional<NumberOrText<int>> positioniterations) {
  check(world);
  if (!velocityiterations.has_value()) {
    world.update(static_cast<float>(dt.value));
  } else {
    world.update(static_cast<float>(dt.value), velocityiterations->value,
                 required(positioniterations, "positioniterations").value);
  }
}

// w_World_setCallbacks and w_World_getCallbacks (wrap_World.cpp:58-70),
// through World::setCallbacks and getCallbacks as Lota's physics patch
// leaves them: begin, end, presolve, and postsolve, each nil or the
// callable and the Proc that calls it. LÖVE checks that each is a function
// before it changes any; Lota::Physics::World#callbacks= checks that each
// answers call.
void set_callbacks(World &world, Rice::Array functions_given) {
  const Rice::Array functions = std::move(functions_given);
  check(world);
  const std::vector<Rice::Object> given = ruby::elements(functions);
  std::array<std::unique_ptr<RubyContactFunction>, 4> made;
  for (std::size_t i = 0; i < made.size(); i++) {
    made.at(i) = function_of<RubyContactFunction>(i < given.size() ? given.at(i) : ruby::nil());
  }
  world.setCallbacks(made.at(0).release(), made.at(1).release(), made.at(2).release(),
                     made.at(3).release());
}

Rice::Array callbacks(World &world) {
  check(world);
  std::array<box2d::ContactFunction *, 4> functions{};
  world.getCallbacks(functions.at(0), functions.at(1), functions.at(2), functions.at(3));
  Rice::Array results = ruby::array_with_room(functions.size());
  for (const box2d::ContactFunction *function : functions) {
    results.push(callable_of<RubyContactFunction>(function), false);
  }
  return results;
}

// w_World_setContactFilter and w_World_getContactFilter
// (wrap_World.cpp:72-84), through World::setContactFilter and
// getContactFilter: nil, or the callable and the Proc that calls it.
void set_contact_filter(World &world, Rice::Object filter_given) {
  const Rice::Object filter = std::move(filter_given);
  check(world);
  world.setContactFilter(function_of<RubyContactFilter>(filter).release());
}

Rice::Object contact_filter(World &world) {
  check(world);
  return callable_of<RubyContactFilter>(world.getContactFilter());
}

// w_World_getBodies, getJoints, and getContacts (wrap_World.cpp:154-179).
Rice::Array world_bodies(const World &world) {
  check(world);
  return objects(world.getBodies());
}

Rice::Array world_joints(const World &world) {
  check(world);
  return objects(world.getJoints());
}

Rice::Array world_contacts(World &world) {
  check(world);
  const auto &contacts = world.getContacts();
  Rice::Array results = ruby::array_with_room(contacts.size());
  for (const auto &contact : contacts) {
    results.push(contact.get(), false);
  }
  return results;
}

// w_World_getGravity (wrap_World.cpp:95-100).
Rice::Array world_gravity(const World &world) {
  check(world);
  float x = 0;
  float y = 0;
  world.getGravity(x, y);
  return floats({x, y});
}

// w_World_getShapesInArea (wrap_World.cpp:194-201): every Shape whose
// bounding box overlaps the area, of the categories in +mask+, all by
// default (0xFFFF).
Rice::Array shapes_in_area(World &world, NumberOrText<double> lx, NumberOrText<double> ly,
                           NumberOrText<double> ux, NumberOrText<double> uy,
                           std::optional<NumberOrText<long long>> mask) {
  check(world);
  return objects(world.getShapesInArea(static_cast<float>(lx.value), static_cast<float>(ly.value),
                                       static_cast<float>(ux.value), static_cast<float>(uy.value),
                                       static_cast<love::uint16>(value_or(mask, every_category))));
}

// The block World:queryShapesInArea and World:rayCast call, as LÖVE calls
// its function there (World.cpp, QueryCallback and RayCastCallback): with
// the Shape, what else the World passes, and the arguments after the
// function, which LÖVE passes on to it.
class BlockQuery final : public box2d::QueryFunction {
public:
  BlockQuery(Rice::Object block, std::vector<Rice::Object> arguments)
      : block_(std::move(block)), arguments_(std::move(arguments)) {}

  // Whether to go on: Ruby's truth, which is Lua's (luax_toboolean).
  bool call(Shape *shape) override {
    Rice::Array arguments = ruby::array_with_room(1 + arguments_.size());
    arguments.push(shape, false);
    for (const Rice::Object &argument : arguments_) {
      arguments.push(argument, false);
    }
    return ruby::truthy(block_.vcall("call", arguments));
  }

private:
  Rice::Object block_;
  std::vector<Rice::Object> arguments_;
};

class BlockRayCast final : public box2d::RayCastFunction {
public:
  BlockRayCast(Rice::Object block, std::vector<Rice::Object> arguments)
      : block_(std::move(block)), arguments_(std::move(arguments)) {}

  // The fraction to clip the ray to, which must be a number.
  float call(Shape *shape, float x, float y, float xn, float yn, float fraction) override {
    constexpr std::size_t hit_arguments = 6;
    Rice::Array arguments = ruby::array_with_room(hit_arguments + arguments_.size());
    arguments.push(shape, false);
    for (const float value : {x, y, xn, yn, fraction}) {
      arguments.push(static_cast<double>(value), false);
    }
    for (const Rice::Object &argument : arguments_) {
      arguments.push(argument, false);
    }
    const Rice::Object result = block_.vcall("call", arguments);
    if (!ruby::reads_as_number(result)) {
      throw love::Exception("Raycast callback didn't return a number!");
    }
    return static_cast<float>(ruby::read<NumberOrText<double>>(result));
  }

private:
  Rice::Object block_;
  std::vector<Rice::Object> arguments_;
};

// w_World_queryShapesInArea (wrap_World.cpp:181-186), with +call+ the
// block, as a Proc, and then the arguments to pass on to it, which
// Lota::Physics::World#query_shapes_in_area gathers into one Array.
void query_shapes_in_area(World &world, NumberOrText<double> lx, NumberOrText<double> ly,
                          NumberOrText<double> ux, NumberOrText<double> uy,
                          Rice::Array call_given) {
  const Rice::Array call = std::move(call_given);
  check(world);
  std::vector<Rice::Object> arguments = ruby::elements(call);
  const Rice::Object block = arguments.empty() ? ruby::nil() : arguments.front();
  if (block.is_nil()) {
    ruby::raise_argument_error("no block given");
  }
  arguments.erase(arguments.begin());
  BlockQuery query(block, std::move(arguments));
  world.queryShapesInArea(static_cast<float>(lx.value), static_cast<float>(ly.value),
                          static_cast<float>(ux.value), static_cast<float>(uy.value), &query);
}

// w_World_rayCast (wrap_World.cpp:203-210), with +call+ as
// query_shapes_in_area takes it.
void ray_cast(World &world, NumberOrText<double> x1, NumberOrText<double> y1,
              NumberOrText<double> x2, NumberOrText<double> y2, Rice::Array call_given) {
  const Rice::Array call = std::move(call_given);
  check(world);
  std::vector<Rice::Object> arguments = ruby::elements(call);
  const Rice::Object block = arguments.empty() ? ruby::nil() : arguments.front();
  if (block.is_nil()) {
    ruby::raise_argument_error("no block given");
  }
  arguments.erase(arguments.begin());
  BlockRayCast raycast(block, std::move(arguments));
  world.rayCast(static_cast<float>(x1.value), static_cast<float>(y1.value),
                static_cast<float>(x2.value), static_cast<float>(y2.value), &raycast);
}

// w_World_rayCastAny and w_World_rayCastClosest (wrap_World.cpp:212-228):
// the Shape hit, the point, the normal, and the fraction, or none, as an
// empty Array (rule 4 of doc/contributors/design/translation.md).
Rice::Array ray_cast_one(World &world, double x1, double y1, double x2, double y2,
                         std::optional<long long> mask, bool any) {
  check(world);
  float x = 0;
  float y = 0;
  float xn = 0;
  float yn = 0;
  float fraction = 0;
  const auto bits = static_cast<love::uint16>(mask.value_or(every_category));
  const auto [fx1, fy1, fx2, fy2] = std::array<float, 4>{
      static_cast<float>(x1),
      static_cast<float>(y1),
      static_cast<float>(x2),
      static_cast<float>(y2),
  };
  Shape *shape = any ? world.rayCastAny(fx1, fy1, fx2, fy2, bits, x, y, xn, yn, fraction)
                     : world.rayCastClosest(fx1, fy1, fx2, fy2, bits, x, y, xn, yn, fraction);
  constexpr std::size_t hit_count = 6;
  Rice::Array results = ruby::array_with_room(shape != nullptr ? hit_count : 0);
  if (shape != nullptr) {
    results.push(shape, false);
    for (const float value : {x, y, xn, yn, fraction}) {
      results.push(static_cast<double>(value), false);
    }
  }
  return results;
}

Rice::Array ray_cast_any(World &world, NumberOrText<double> x1, NumberOrText<double> y1,
                         NumberOrText<double> x2, NumberOrText<double> y2,
                         std::optional<NumberOrText<long long>> mask) {
  return ray_cast_one(world, x1.value, y1.value, x2.value, y2.value, held(mask), true);
}

Rice::Array ray_cast_closest(World &world, NumberOrText<double> x1, NumberOrText<double> y1,
                             NumberOrText<double> x2, NumberOrText<double> y2,
                             std::optional<NumberOrText<long long>> mask) {
  return ray_cast_one(world, x1.value, y1.value, x2.value, y2.value, held(mask), false);
}

// SPDX-SnippetEnd

} // namespace

void define_physics_world(const Rice::Module &native) {
  // Their other methods are generated (ext/lota/native/generated/physics.cpp).
  Methods(define_engine_class<World>(native, "World"))
      .method("update", &world_update, Rice::Arg("dt"),
              Rice::Arg("velocityiterations") = std::optional<NumberOrText<int>>(),
              Rice::Arg("positioniterations") = std::optional<NumberOrText<int>>())
      .method("set_callbacks", &set_callbacks, Rice::Arg("functions"))
      .method("callbacks", &callbacks)
      .method("set_contact_filter", &set_contact_filter, Rice::Arg("filter"))
      .method("contact_filter", &contact_filter)
      .method("bodies", &world_bodies)
      .method("joints", &world_joints)
      .method("contacts", &world_contacts)
      .method("gravity", &world_gravity)
      .method("shapes_in_area", &shapes_in_area, Rice::Arg("lx"), Rice::Arg("ly"), Rice::Arg("ux"),
              Rice::Arg("uy"), Rice::Arg("mask") = std::optional<NumberOrText<long long>>())
      .method("query_shapes_in_area", &query_shapes_in_area, Rice::Arg("lx"), Rice::Arg("ly"),
              Rice::Arg("ux"), Rice::Arg("uy"), Rice::Arg("call"))
      .method("ray_cast", &ray_cast, Rice::Arg("x1"), Rice::Arg("y1"), Rice::Arg("x2"),
              Rice::Arg("y2"), Rice::Arg("call"))
      .method("ray_cast_any", &ray_cast_any, Rice::Arg("x1"), Rice::Arg("y1"), Rice::Arg("x2"),
              Rice::Arg("y2"), Rice::Arg("mask") = std::optional<NumberOrText<long long>>())
      .method("ray_cast_closest", &ray_cast_closest, Rice::Arg("x1"), Rice::Arg("y1"),
              Rice::Arg("x2"), Rice::Arg("y2"),
              Rice::Arg("mask") = std::optional<NumberOrText<long long>>());
}

} // namespace lota::native
