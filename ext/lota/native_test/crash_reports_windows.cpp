// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// report_crashes on Windows (crash_reports.cpp).

#include "native_test/crash_reports.hpp"

#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <format>
#include <string>

#include <windows.h>

namespace lota::native_test {

namespace {

// The calling thread's name, which SDL gives each thread it starts. The
// program is ending, so nothing frees what Windows allocates for it.
std::string thread_name() {
  PWSTR name = nullptr;
  GetThreadDescription(GetCurrentThread(), &name);
  return name == nullptr ? "" : std::filesystem::path(name).string();
}

// Writes what an exception that nothing handled was and the name of the
// thread that raised it, since Windows finds no names for the functions in
// its stack that a DLL doesn't export. Then has Ruby report it: the C
// runtime keeps one handler of SIGABRT for every thread, which is Ruby's.
LONG CALLBACK report_exception(EXCEPTION_POINTERS *exception) {
  const EXCEPTION_RECORD &record = *exception->ExceptionRecord;
  std::fputs(std::format("\nException {:#010x} at {} on the thread \"{}\"\n", record.ExceptionCode,
                         record.ExceptionAddress, thread_name())
                 .c_str(),
             stderr);
  std::abort();
}

} // namespace

void report_crashes() { SetUnhandledExceptionFilter(report_exception); }

} // namespace lota::native_test
