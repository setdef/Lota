// SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
// SPDX-License-Identifier: AGPL-3.0-or-later

// report_crashes' part in liblota_dialogs (crash_reports.cpp), which every
// program the tests start loads first on Linux (tasks/test_files.rb): two
// definitions that come before the C library's.
//
// Its sigfillset's set of every signal leaves out those of a crash. LÖVE
// starts each of its threads with every signal blocked
// (vendor/love/src/modules/thread/threads.cpp, disableSignals), so that the
// main thread gets those sent to the program. A crash's signal goes to the
// thread that crashed, and where that thread blocks it, Linux ends the
// process without calling Ruby's handler, so nothing says what crashed.
//
// Its dladdr finds nothing in the vDSO, the code the kernel maps into every
// process with no file. Ruby names the functions in a crash's stack by
// opening the file dladdr gives for each, and at one it can't open, it
// prints bare addresses for that frame and every later one (addr2line.c,
// rb_dump_backtrace_with_lines). On ARM64 the handler of every signal
// returns through the vDSO, above all the frames that say where the thread
// crashed.

#include "next_definition.hpp"

#include <array>
#include <bit>
#include <cstdint>

#include <dlfcn.h>
#include <elf.h>
#include <sys/auxv.h>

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

__attribute__((visibility("default"))) int lota_find_address(const void *address,
                                                             Dl_info *found) __asm__("dladdr");

int lota_find_address(const void *address, Dl_info *found) {
  using Dladdr = int(const void *, Dl_info *);
  static auto *const next = lota::native_test::next_definition<Dladdr>("dladdr");
  const int result = next(address, found);
  const bool in_the_vdso =
      result != 0 && std::bit_cast<std::uintptr_t>(found->dli_fbase) == getauxval(AT_SYSINFO_EHDR);
  return in_the_vdso ? 0 : result;
}
}
