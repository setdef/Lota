// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// How a library the tests preload reaches the definition it stands in
// front of (offline_linux.cpp).

#ifndef LOTA_NATIVE_TEST_NEXT_DEFINITION_HPP
#define LOTA_NATIVE_TEST_NEXT_DEFINITION_HPP

#include <dlfcn.h>

namespace lota::native_test {

// The C library's definition of +name+: the next after the calling
// library's (dlsym's RTLD_NEXT), which dlsym hands back as a void *.
template <typename Function> Function *next_definition(const char *name) {
  // NOLINTNEXTLINE(cppcoreguidelines-pro-type-reinterpret-cast)
  return reinterpret_cast<Function *>(dlsym(RTLD_NEXT, name));
}

} // namespace lota::native_test

#endif
