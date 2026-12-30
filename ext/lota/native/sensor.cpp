// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/sensor.hpp"

#include "native/binding.hpp"

#include "common/Module.h"
#include "sensor/Sensor.h"
#include "sensor/sdl/Sensor.h"

namespace lota::native {

using love::sensor::Sensor;

namespace {

// luaopen_love_sensor (vendor/love/src/modules/sensor/wrap_Sensor.cpp:
// 108-124) creates SDL's sensor module once; it then lives as long as the
// process, as LÖVE's lives until the game quits. The event module passes
// a sensor's readings only while it is open and the sensor enabled
// (event/sdl/Event.cpp:579-610).
void open() { open_module<Sensor, love::sensor::sdl::Sensor>(love::Module::M_SENSOR); }

// Whether the module is open, as a game asks with "if love.sensor then".
bool is_open() { return love::Module::getInstance<Sensor>(love::Module::M_SENSOR) != nullptr; }

} // namespace

void define_sensor(const Rice::Module &native) {
  Methods(Rice::define_module_under(native, "Sensor"))
      .function("open", &open)
      .function("open?", &is_open);
}

} // namespace lota::native
