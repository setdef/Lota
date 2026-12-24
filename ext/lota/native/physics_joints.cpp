// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// love.physics' Joints, of every kind, and Contacts.

#include "native/binding.hpp"
#include "native/physics_module.hpp"
#include "native/ruby.hpp"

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

// w_Joint_getAnchors and w_Joint_getReactionForce (wrap_Joint.cpp:111-123).
Rice::Array anchors(Joint &joint) {
  check(joint);
  float x1 = 0;
  float y1 = 0;
  float x2 = 0;
  float y2 = 0;
  joint.getAnchors(x1, y1, x2, y2);
  return floats({x1, y1, x2, y2});
}

Rice::Array reaction_force(Joint &joint, NumberOrText<double> dt) {
  check(joint);
  float x = 0;
  float y = 0;
  joint.getReactionForce(static_cast<float>(dt.value), x, y);
  return floats({x, y});
}

// The joints' getters that LÖVE pushes from inside the joint, through
// their methods as Lota's physics patch leaves them, each filling two or
// four floats: w_MouseJoint_getTarget (wrap_MouseJoint.cpp:47-52),
// w_MotorJoint_getLinearOffset (wrap_MotorJoint.cpp:47-52),
// w_PrismaticJoint_getLimits and getAxis (wrap_PrismaticJoint.cpp:
// 160-172), w_RevoluteJoint_getLimits (wrap_RevoluteJoint.cpp:160-165),
// w_WheelJoint_getAxis (wrap_WheelJoint.cpp:135-140), and
// w_PulleyJoint_getGroundAnchors (wrap_PulleyJoint.cpp:38-43). LÖVE
// removes the Joint from the stack first so that each pushes onto an empty
// one, which nothing here needs.
Rice::Array mouse_joint_target(box2d::MouseJoint &joint) {
  check(joint);
  float a = 0;
  float b = 0;
  joint.getTarget(a, b);
  return floats({a, b});
}

Rice::Array motor_linear_offset(const box2d::MotorJoint &joint) {
  check(joint);
  float a = 0;
  float b = 0;
  joint.getLinearOffset(a, b);
  return floats({a, b});
}

Rice::Array prismatic_limits(box2d::PrismaticJoint &joint) {
  check(joint);
  float a = 0;
  float b = 0;
  joint.getLimits(a, b);
  return floats({a, b});
}

Rice::Array prismatic_axis(box2d::PrismaticJoint &joint) {
  check(joint);
  float a = 0;
  float b = 0;
  joint.getAxis(a, b);
  return floats({a, b});
}

Rice::Array revolute_limits(box2d::RevoluteJoint &joint) {
  check(joint);
  float a = 0;
  float b = 0;
  joint.getLimits(a, b);
  return floats({a, b});
}

Rice::Array wheel_axis(box2d::WheelJoint &joint) {
  check(joint);
  float a = 0;
  float b = 0;
  joint.getAxis(a, b);
  return floats({a, b});
}

Rice::Array pulley_ground_anchors(box2d::PulleyJoint &joint) {
  check(joint);
  float x1 = 0;
  float y1 = 0;
  float x2 = 0;
  float y2 = 0;
  joint.getGroundAnchors(x1, y1, x2, y2);
  return floats({x1, y1, x2, y2});
}

// w_Contact_getNormal and getPositions (wrap_Contact.cpp:39-49).
Rice::Array normal(Contact &contact) {
  check(contact);
  float x = 0;
  float y = 0;
  contact.getNormal(x, y);
  return floats({x, y});
}

Rice::Array positions(Contact &contact) {
  check(contact);
  const auto &values = contact.getPositions();
  Rice::Array results = ruby::array_with_room(values.size());
  for (const float value : values) {
    results.push(static_cast<double>(value), false);
  }
  return results;
}

// SPDX-SnippetEnd

} // namespace

void define_physics_joints(const Rice::Module &native) {
  // Their other methods are generated (ext/lota/native/generated/physics*.cpp).
  Methods(define_engine_class<Joint>(native, "Joint"))
      .method("anchors", &anchors)
      .method("reaction_force", &reaction_force, Rice::Arg("dt"))
      .method("set_user_data", &joint_set_user_data, Rice::Arg("value"))
      .method("user_data", &joint_user_data);
  define_engine_class<box2d::DistanceJoint, Joint>(native, "DistanceJoint");
  define_engine_class<box2d::FrictionJoint, Joint>(native, "FrictionJoint");
  define_engine_class<box2d::GearJoint, Joint>(native, "GearJoint");
  Methods(define_engine_class<box2d::MotorJoint, Joint>(native, "MotorJoint"))
      .method("linear_offset", &motor_linear_offset);
  Methods(define_engine_class<box2d::MouseJoint, Joint>(native, "MouseJoint"))
      .method("target", &mouse_joint_target);
  Methods(define_engine_class<box2d::PrismaticJoint, Joint>(native, "PrismaticJoint"))
      .method("limits", &prismatic_limits)
      .method("axis", &prismatic_axis);
  Methods(define_engine_class<box2d::PulleyJoint, Joint>(native, "PulleyJoint"))
      .method("ground_anchors", &pulley_ground_anchors);
  Methods(define_engine_class<box2d::RevoluteJoint, Joint>(native, "RevoluteJoint"))
      .method("limits", &revolute_limits);
  define_engine_class<box2d::RopeJoint, Joint>(native, "RopeJoint");
  define_engine_class<box2d::WeldJoint, Joint>(native, "WeldJoint");
  Methods(define_engine_class<box2d::WheelJoint, Joint>(native, "WheelJoint"))
      .method("axis", &wheel_axis);
  Methods(define_engine_class<Contact>(native, "Contact"))
      .method("normal", &normal)
      .method("positions", &positions);
}

} // namespace lota::native
