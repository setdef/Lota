// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/keyboard.hpp"

#include "native/binding.hpp"

#include "common/Module.h"
#include "keyboard/Keyboard.h"
#include "keyboard/sdl/Keyboard.h"
namespace lota::native {

using love::keyboard::Keyboard;

namespace {

// luaopen_love_keyboard (vendor/love/src/modules/keyboard/
// wrap_Keyboard.cpp:230-248) creates SDL's keyboard module once; it then
// lives as long as the process, as LÖVE's lives until the game quits. The
// event module asks it whether to pass on repeated key presses
// (event/sdl/Event.cpp:284-290), and it starts with key repeat off.
void open() { open_module<Keyboard, love::keyboard::sdl::Keyboard>(love::Module::M_KEYBOARD); }

// Whether the module is open, as a game asks with "if love.keyboard then".
bool is_open() { return love::Module::getInstance<Keyboard>(love::Module::M_KEYBOARD) != nullptr; }

} // namespace

void define_keyboard(const Rice::Module &native) {
  Methods(Rice::define_module_under(native, "Keyboard"))
      .function("open", &open)
      .function("open?", &is_open);
}

} // namespace lota::native
