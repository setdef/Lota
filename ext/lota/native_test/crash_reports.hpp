// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// What a test process prints when it crashes (crash_reports.cpp).

#ifndef LOTA_NATIVE_TEST_CRASH_REPORTS_HPP
#define LOTA_NATIVE_TEST_CRASH_REPORTS_HPP

namespace lota::native_test {

// Has Ruby report the crashes it would leave unreported.
void report_crashes();

// Crashes the program on a thread LÖVE starts, as a fault in the engine's
// own threads would.
[[noreturn]] void crash_on_a_thread();

} // namespace lota::native_test

#endif
