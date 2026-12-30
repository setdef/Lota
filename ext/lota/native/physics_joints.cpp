// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.physics' Joints, of every kind, and Contacts.

#include "native/binding.hpp"
#include "native/physics_module.hpp"

#include "physics/box2d/Contact.h"
#include "physics/box2d/DistanceJoint.h"
#include "physics/box2d/FrictionJoint.h"
#include "physics/box2d/GearJoint.h"
#include "physics/box2d/Joint.h"
#include "physics/box2d/MotorJoint.h"
#include "physics/box2d/MouseJoint.h"
#include "physics/box2d/PrismaticJoint.h"
#include "physics/box2d/PulleyJoint.h"
#include "physics/box2d/RevoluteJoint.h"
#include "physics/box2d/RopeJoint.h"
#include "physics/box2d/WeldJoint.h"
#include "physics/box2d/WheelJoint.h"

#include <utility>

namespace lota::native {

namespace box2d = love::physics::box2d;
using box2d::Contact;
using box2d::Joint;
using physics_module::check;
using physics_module::floats;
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

void joint_set_user_data(Joint &joint, Rice::Object value_given) {
  const Rice::Object value = std::move(value_given);
  check(joint);
  joint.setUserData(reference_to(value));
}

Rice::Object joint_user_data(const Joint &joint) {
  check(joint);
  return value_of(joint.getUserData());
}

// w_Joint_getReactionForce (wrap_Joint.cpp:118-123).
Rice::Array reaction_force(Joint &joint, NumberOrText<double> dt) {
  check(joint);
  float x = 0;
  float y = 0;
  joint.getReactionForce(static_cast<float>(dt.value), x, y);
  return floats({x, y});
}

// SPDX-SnippetEnd

} // namespace

void define_physics_joints(const Rice::Module &native) {
  // Their other methods are generated (ext/lota/native/generated/physics*.cpp).
  Methods(define_engine_class<Joint>(native, "Joint"))
      .method("reaction_force", &reaction_force, Rice::Arg("dt"))
      .method("set_user_data", &joint_set_user_data, Rice::Arg("value"))
      .method("user_data", &joint_user_data);
  define_engine_class<box2d::DistanceJoint, Joint>(native, "DistanceJoint");
  define_engine_class<box2d::FrictionJoint, Joint>(native, "FrictionJoint");
  define_engine_class<box2d::GearJoint, Joint>(native, "GearJoint");
  define_engine_class<box2d::MotorJoint, Joint>(native, "MotorJoint");
  define_engine_class<box2d::MouseJoint, Joint>(native, "MouseJoint");
  define_engine_class<box2d::PrismaticJoint, Joint>(native, "PrismaticJoint");
  define_engine_class<box2d::PulleyJoint, Joint>(native, "PulleyJoint");
  define_engine_class<box2d::RevoluteJoint, Joint>(native, "RevoluteJoint");
  define_engine_class<box2d::RopeJoint, Joint>(native, "RopeJoint");
  define_engine_class<box2d::WeldJoint, Joint>(native, "WeldJoint");
  define_engine_class<box2d::WheelJoint, Joint>(native, "WheelJoint");
  define_engine_class<Contact>(native, "Contact");
}

} // namespace lota::native
