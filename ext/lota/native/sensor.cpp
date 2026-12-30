// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

#include "native/sensor.hpp"

#include "native/binding.hpp"
#include "native/errors.hpp"

#include "common/Exception.h"
#include "common/Module.h"
#include "sensor/Sensor.h"
#include "sensor/sdl/Sensor.h"

#include <string>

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

Sensor &module() {
  auto *instance = love::Module::getInstance<Sensor>(love::Module::M_SENSOR);
  if (instance == nullptr) {
    throw love::Exception("Lota::Sensor is not open.");
  }
  return *instance;
}

// SPDX-SnippetBegin
// SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
// SPDX-License-Identifier: Zlib
//
// Ported from vendor/love/src/modules/sensor/wrap_Sensor.cpp, as cited
// below, and changed to take its arguments from Rice instead of a
// lua_State and to return Ruby values instead of pushing Lua ones.

// luax_checksensortype (lines 31-40): the sensor type +name+ names, or
// ArgumentError, which LÖVE raises naming a "sensor mode".
Sensor::SensorType sensor_type(const std::string &name) {
  Sensor::SensorType type = Sensor::SENSOR_MAX_ENUM;
  if (!Sensor::getConstant(name.c_str(), type)) {
    raise_enum_error("sensor mode", Sensor::getConstants(type), name);
  }
  return type;
}

// w_getData (lines 67-79): what the sensor of the type reads.
Rice::Array data(const TextOrNumber &name) {
  const Sensor::SensorType type = sensor_type(name);
  Rice::Array values;
  for (const float value : module().getData(type)) {
    values.push(static_cast<double>(value), false);
  }
  return values;
}

// SPDX-SnippetEnd

} // namespace

void define_sensor(const Rice::Module &native) {
  Methods(Rice::define_module_under(native, "Sensor"))
      .function("open", &open)
      .function("open?", &is_open)
      .function("data", &data, Rice::Arg("sensor_type"));
}

} // namespace lota::native
