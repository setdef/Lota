// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// What the files of love.physics' hand-written bindings share. A binding
// file takes too long to compile as one for a change to it to be built and
// checked within a minute, so they are five: the World (physics_world.cpp),
// its Bodies (physics_bodies.cpp), their Shapes (physics_shapes.cpp), the
// Joints and Contacts between them (physics_joints.cpp), and the module,
// which makes them all (physics.cpp).

#ifndef LOTA_NATIVE_PHYSICS_MODULE_HPP
#define LOTA_NATIVE_PHYSICS_MODULE_HPP

#include "native/binding.hpp"
#include "native/ruby.hpp"

#include "common/Exception.h"
#include "physics/box2d/Body.h"
#include "physics/box2d/Contact.h"
#include "physics/box2d/Joint.h"
#include "physics/box2d/Reference.h"
#include "physics/box2d/World.h"

#include <array>
#include <cstddef>
#include <initializer_list>
#include <memory>
#include <string>
#include <vector>

namespace lota::native {

// Each defines its classes' methods on <native> (define_physics).
void define_physics_world(const Rice::Module &native);
void define_physics_bodies(const Rice::Module &native);
void define_physics_shapes(const Rice::Module &native);
void define_physics_joints(const Rice::Module &native);

namespace physics_module {

namespace box2d = love::physics::box2d;
using box2d::Body;
using box2d::Contact;
using box2d::Joint;
using box2d::World;

// A Ruby value the engine keeps for the game, where LÖVE keeps a Lua
// value in a Reference (ext/lota/engine/physics.patch, Reference.h): a
// Body's, Shape's, or Joint's user data. It is a root of Ruby's garbage
// collector from when the engine takes it until the engine lets go of it,
// as a Lua reference keeps its value in the registry. The engine deletes
// it, sometimes while Ruby collects an object whose release destroys a
// World, so its destructor only unregisters the address, which allocates
// nothing.
class RubyReference final : public box2d::Reference {
public:
  explicit RubyReference(const Rice::Object &value) : root_(value) {}

  // Reference::unref: lets the value go, as luaL_unref does, so a
  // destroyed Body's user data reads as nil.
  void unref() override { root_.clear(); }

  [[nodiscard]] Rice::Object value() const { return root_.value(); }

private:
  ruby::Root root_;
};

// A new RubyReference of +value+, for the engine object that takes it.
inline box2d::Reference *reference_to(const Rice::Object &value) {
  return std::make_unique<RubyReference>(value).release();
}

// The value +reference+, which Lota made, holds, or nil when there is none.
inline Rice::Object value_of(const box2d::Reference *reference) {
  const auto *ruby = dynamic_cast<const RubyReference *>(reference);
  return (ruby == nullptr) ? ruby::nil() : ruby->value();
}

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from LÖVE's C++, as cited below (vendor/love/src/modules/physics/
// box2d), and changed to take its arguments from Rice instead of a
// lua_State; where a wrap function called a method Lota's physics patch
// changed, the port calls the method as the patch leaves it.

// An object a module function reads, which must be given, as LÖVE's
// luax_checktype requires; Rice passes nil as nullptr.
template <typename T> T *present(T *object) {
  if (object == nullptr) {
    ruby::raise_type_error(std::string("wrong argument type nil (expected ") + T::type.getName() +
                           ")");
  }
  return object;
}

// The checks LÖVE's luax_checkbody, luax_checkworld, and luax_checkjoint
// make of the object they read (wrap_Body.cpp:32-38, wrap_World.cpp:30-36,
// wrap_Joint.cpp:78-84), and luax_checkcontact (wrap_Contact.cpp:31-37).
inline void check(const Body &body) {
  if (body.body == nullptr) {
    throw love::Exception("Attempt to use destroyed body.");
  }
}

inline void check(const World &world) {
  if (!world.isValid()) {
    throw love::Exception("Attempt to use destroyed world.");
  }
}

inline void check(const Joint &joint) {
  if (!joint.isValid()) {
    throw love::Exception("Attempt to use destroyed joint.");
  }
}

// The same checks of an object a module function reads by pointer, which
// must also be given.
template <typename T> void check(T *object) { check(*present(object)); }

inline void check(Contact &contact) {
  if (!contact.isValid()) {
    throw love::Exception("Attempt to use destroyed contact.");
  }
}

// The numbers +values+ holds from +offset+ on, N of them, as floats, as
// LÖVE casts each Lua number it reads.
template <std::size_t N>
std::array<float, N> take(const std::vector<double> &values, std::size_t offset) {
  std::array<float, N> taken{};
  for (std::size_t i = 0; i < N; i++) {
    taken.at(i) = static_cast<float>(values.at(offset + i));
  }
  return taken;
}

// Each number of an Array, as a Lua number, a double.
inline std::vector<double> numbers(const Rice::Array &array) {
  std::vector<double> values;
  for (const auto item : array) {
    values.push_back(ruby::read<NumberOrText<double>>(item));
  }
  return values;
}

// The argument at +index+ of +values+, or nil past their end, as Lua
// reads an argument it was not given.
inline Rice::Object argument(const std::vector<Rice::Object> &values, std::size_t index) {
  return (index < values.size()) ? values.at(index) : Rice::Object(Qnil);
}

inline Rice::Array floats(std::initializer_list<float> values) {
  Rice::Array results = ruby::array_with_room(values.size());
  for (const float value : values) {
    results.push(static_cast<double>(value), false);
  }
  return results;
}

template <typename T> Rice::Array objects(const std::vector<T> &values) {
  Rice::Array results = ruby::array_with_room(values.size());
  for (const auto &value : values) {
    results.push(value, false);
  }
  return results;
}

// SPDX-SnippetEnd

} // namespace physics_module

} // namespace lota::native

#endif // LOTA_NATIVE_PHYSICS_MODULE_HPP
