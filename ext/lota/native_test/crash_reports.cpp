// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// Ruby reports a crash with the C stack of the thread that crashed, which
// is all that says where a thread that runs no Ruby was. It leaves some
// crashes unreported (signal.c, install_sighandler), so a test process
// that has one would end in silence:
//
// - On macOS and Linux, a SIGTRAP, by which Apple's libraries and Clang's
//   __builtin_trap stop a program on ARM64.
// - On Windows, any crash on a thread Ruby didn't start, since the C
//   runtime keeps the handlers that signal() sets for each thread apart
//   (crash_reports_windows.cpp).
//
// On Linux, LÖVE also starts its threads with every signal blocked, which
// crash_reports_linux.cpp prevents.

#include "native_test/crash_reports.hpp"

#include "common/Object.h"
#include "thread/threads.h"

#include <memory>
#include <stdexcept>

#ifndef _WIN32
// POSIX's header, whose names <csignal> doesn't promise. macOS's SDK
// declares some of them in sys/signal.h.
extern "C" {
#include <signal.h>
#ifdef __APPLE__
#include <sys/signal.h>
#endif
}
#endif

namespace lota::native_test {

namespace {

// LÖVE's kind of thread, as its video and audio modules make.
class CrashingThread final : public love::thread::Threadable {
public:
  CrashingThread() { threadName = "CrashingThread"; }

  // Raises SIGTRAP on ARM64, SIGILL on x86_64, and an exception on Windows.
  void threadFunction() override { __builtin_trap(); }
};

} // namespace

void crash_on_a_thread() {
  const love::StrongRef<CrashingThread> thread(std::make_unique<CrashingThread>().release(),
                                               love::Acquire::NORETAIN);
  thread->start();
  thread->wait();
  throw std::runtime_error("the thread did not crash");
}

#ifndef _WIN32
void report_crashes() {
  // Ruby's handler of SIGILL reports the crash, then ends the process by
  // the signal it was given.
  struct sigaction reported{};
  if (sigaction(SIGILL, nullptr, &reported) == 0) {
    sigaction(SIGTRAP, &reported, nullptr);
  }
}
#endif

} // namespace lota::native_test
