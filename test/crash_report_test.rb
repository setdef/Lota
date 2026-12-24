# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native/native_helper"

# What a test process prints when a thread that runs no Ruby crashes, as
# one of LÖVE's can (ext/lota/native_test/crash_reports.cpp): enough to say
# which test was running, which thread crashed, and where. It's no native
# test, since Ruby's report takes minutes under the sanitizers on macOS
# (tasks/sanitized_build.rb, OPTIONS).
class CrashReportTest < Minitest::Test
  include NativeHelper

  def test_a_crash_on_loves_thread_names_the_test_the_thread_and_the_library
    output, status = ruby_of_its_own("-e", <<~RUBY)
      require "./test/native/native_helper"
      class CrashingTest < Minitest::Test
        def test_a_crash = LotaNativeTest.crash_on_a_thread
      end
    RUBY

    refute_predicate status, :success?
    assert_includes output, "[BUG]"
    assert_includes output, "* Loaded script: CrashingTest#test_a_crash"
    # On Windows, Ruby names no function of a DLL's that the DLL doesn't
    # export, and on ARM64 its stack has none of the thread's frames, so
    # there the line above its report has the library and the thread's name.
    # Elsewhere, thread_runner is where each of LÖVE's threads starts
    # (vendor/love/src/modules/thread/sdl/Thread.cpp).
    if TestHome::WINDOWS
      assert_match(/^Exception .* in .*lota_native_test\.so\+0x\h+ on the thread "CrashingThread"$/, output)
    else
      assert_match(/C level backtrace information(?:(?!^-- ).)*lota_native_test\./m, output)
      assert_match(/thread_runner/, output)
    end
  end
end
