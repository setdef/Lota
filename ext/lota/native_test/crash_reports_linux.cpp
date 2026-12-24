// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// report_crashes' part in liblota_dialogs (crash_reports.cpp), which every
// program the tests start loads first on Linux (tasks/test_files.rb): a
// sigfillset whose set of every signal leaves out those of a crash.
//
// LÖVE starts each of its threads with every signal blocked
// (vendor/love/src/modules/thread/threads.cpp, disableSignals), so that the
// main thread gets those sent to the program. A crash's signal goes to the
// thread that crashed, and where that thread blocks it, Linux ends the
// process without calling Ruby's handler, so nothing says what crashed.

#include <array>

// POSIX's header, whose names <csignal> doesn't promise.
extern "C" {
#include <signal.h>
}

// sigset_t, named through a member of its type: glibc declares sigset_t
// itself only in a private header, bits/types/sigset_t.h.
using Action = struct sigaction;
using Signals = decltype(Action::sa_mask);

extern "C" {

// Takes the C library's name in the symbol table, and another in C++, as
// offline_linux.cpp's do.
__attribute__((visibility("default"))) int
lota_fill_signals(Signals *signals) __asm__("sigfillset");

int lota_fill_signals(Signals *signals) {
  constexpr std::array<int, 6> CRASHES{SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT, SIGTRAP};
  sigemptyset(signals);
  for (int signal = 1; signal <= SIGRTMAX; ++signal) {
    // Fails for the two that glibc keeps for itself, which stay out.
    sigaddset(signals, signal);
  }
  for (const int crash : CRASHES) {
    sigdelset(signals, crash);
  }
  return 0;
}
}
