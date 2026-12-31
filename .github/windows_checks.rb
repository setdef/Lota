# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The checks the Windows jobs of .github/workflows/ci.yml run, in the Ruby
# mise.toml pins, without Bundler, whose Gemfile has gems that this Ruby
# would have to compile. Each is a command, and a class in
# tasks/windows_checks/ says how it judges:
#
# [notices BUILD SOURCE] Lists the files of SOURCE that ninja compiled in
#   BUILD by the notices and licenses they state, for ext/lota/licenses.rb.
# [werror COMPILE_COMMANDS] Fails when the extension's compile command, from
#   CMake's compilation database, lets a warning pass.
# [tidy COMPILE_COMMANDS] Fails when clang-tidy finds something in the C++
#   that only Windows compiles.
# [closure] Fails when a DLL that Lota's binaries import is neither Windows',
#   Ruby's, nor Lota's.
# [load] Fails when Windows finds a DLL of Lota's anywhere but in
#   lib/lota/libraries, with others of the same names on the PATH.
# [opengl] Fails when SDL makes no OpenGL context for a window.
# [restart] Fails when a game that restarts loses the value it hands over, or
#   leaves its process.
# [package] Builds the precompiled gem into pkg/.
# [deliver GEM...] Installs the precompiled gems into an empty GEM_HOME and
#   runs lota from them.
# [mesa BIN [FOLDER]] Copies Mesa's OpenGL, and what it needs, from the folder
#   BIN to beside Ruby's program, or into FOLDER.
# [tests LOGS [--quick] [--shared | --desktop]] Runs each file of rake test's
#   suite in a Ruby of its own, but for what tasks/windows_excluded.rb names,
#   and keeps what each printed in LOGS. --quick leaves out what the quick
#   gate does (QUICK_EXCLUDE in tasks/test_suites.rb). --shared leaves out the
#   tests that need the desktop to themselves (tasks/windows_desktop.rb), and
#   --desktop runs those alone. Without --quick and --desktop, it also fails
#   when the tests miss more code than .config/coverage/windows.yml allows.

require_relative "../tasks/windows_checks"

$stdout.sync = true
exit WindowsChecks.run(ARGV)
