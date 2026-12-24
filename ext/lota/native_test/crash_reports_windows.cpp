// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// report_crashes on Windows (crash_reports.cpp).

#include "native_test/crash_reports.hpp"

#include <array>
#include <bit>
#include <cstddef>
#include <cstdint>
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

// The longest path Windows gives, with its ending null (limits.h's
// PATH_MAX is the older limit, 260).
constexpr std::size_t LONGEST_PATH = 32768;

// " in ", the file of the library that holds the code at +address+, and the
// address's offset in it, which stays the same from run to run, as the
// address doesn't; or "" where no library does, as after a call through a
// null pointer.
std::string library_at(const void *address) {
  HMODULE library = nullptr;
  std::array<wchar_t, LONGEST_PATH> path{};
  if (GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                             GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                         static_cast<LPCWSTR>(address), &library) == 0 ||
      GetModuleFileNameW(library, path.data(), static_cast<DWORD>(path.size())) == 0) {
    return "";
  }
  const auto offset =
      std::bit_cast<std::uintptr_t>(address) - std::bit_cast<std::uintptr_t>(library);
  return std::format(" in {}+{:#x}", std::filesystem::path(path.data()).string(), offset);
}

// Writes what an exception that nothing handled was, the library whose code
// raised it, and the name of the thread it was raised on, since Windows
// finds no names for the functions in a stack that a DLL doesn't export,
// and on ARM64 Ruby's report has none of the thread's frames. Then has Ruby
// report it: the C runtime keeps one handler of SIGABRT for every thread,
// which is Ruby's.
LONG CALLBACK report_exception(EXCEPTION_POINTERS *exception) {
  const EXCEPTION_RECORD &record = *exception->ExceptionRecord;
  std::fputs(std::format("\nException {:#010x} at {}{} on the thread \"{}\"\n",
                         record.ExceptionCode, record.ExceptionAddress,
                         library_at(record.ExceptionAddress), thread_name())
                 .c_str(),
             stderr);
  std::abort();
}

} // namespace

void report_crashes() { SetUnhandledExceptionFilter(report_exception); }

} // namespace lota::native_test
