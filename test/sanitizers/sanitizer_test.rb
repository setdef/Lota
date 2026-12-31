# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../native/native_helper"
require "rbconfig"
require "tmpdir"

# rake test:native only (tasks/test.rake): the sanitizers are loaded, and
# they report each deliberate bug in the test-only extension. Each bug runs
# in a child Ruby, which the report ends.
class SanitizerTest < Minitest::Test
  include NativeHelper

  parallelize_me!

  # How long a child Ruby that runs a Ractor may take before it is killed,
  # so a hang fails the test that started it, with the child's output
  # (NativeHelper#ruby_of_its_own), rather than outlasting the suite.
  CHILD_TIMEOUT = 120

  def sanitized_lib
    File.dirname(loaded("lota_native_test"))
  end

  # Runs +script+ in a child Ruby that loads the sanitized extensions, as
  # this process did; it inherits DYLD_INSERT_LIBRARIES (strip_env=0,
  # tasks/sanitized_build.rb), or LD_PRELOAD on Linux. Before the script runs, C++ holds the only
  # reference to a Counted: the wrapper that made it was on a finished
  # thread's stack, and has been collected.
  def run_bug(script)
    capture2e({}, RbConfig.ruby, "-I#{sanitized_lib}", "-e", <<~RUBY)
      require "lota_native_test"
      Thread.new { LotaNativeTest.hold(LotaNativeTest::Counted.new) }.join
      GC.start
      abort "C++ does not hold the only reference" unless LotaNativeTest.held_reference_count == 1
      #{script}
      puts "the bug went unreported"
    RUBY
  end

  # A sanitizer's report ends the child with the sanitizer's exit status,
  # 1, on every platform, not through abort, whose SIGABRT Ruby's handler
  # turns into a crash report that under ASan takes minutes on macOS
  # (tasks/sanitized_build.rb, OPTIONS). A child killed after
  # CHILD_TIMEOUT has no exit status.
  def assert_ended_by_its_report(output, status)
    assert_equal 1, status.exitstatus, output
    refute_includes output, "[BUG]"
  end

  def test_the_extensions_are_the_sanitized_build
    assert LotaNativeTest.sanitized?, "lota_native_test was built without the sanitizers"
    assert_equal sanitized_lib, File.dirname(File.dirname(loaded("lota/native")))
    variable, runtime = TestHome::LINUX ? %w[LD_PRELOAD libasan] : %w[DYLD_INSERT_LIBRARIES libclang_rt.asan]
    assert_includes ENV.fetch(variable, ""), runtime
  end

  def test_asan_reports_a_read_after_free
    output, status = run_bug("LotaNativeTest.use_after_free")

    assert_ended_by_its_report output, status
    assert_includes output, "ERROR: AddressSanitizer: heap-use-after-free"
    assert_includes output, "use_after_free"
    refute_includes output, "the bug went unreported"
  end

  # A binding that adopts a reference it was never given: collecting its
  # wrapper frees the object while C++ still holds it, so C++'s own release
  # touches freed memory, inside love::Object::release.
  def test_asan_reports_a_release_after_the_last_reference_is_gone
    output, status = run_bug(<<~RUBY)
      Thread.new { LotaNativeTest.mistakenly_adopted }.join
      GC.start
      LotaNativeTest.drop
    RUBY

    assert_ended_by_its_report output, status
    assert_includes output, "ERROR: AddressSanitizer: heap-use-after-free"
    assert_includes output, "love::Object::release()"
    refute_includes output, "the bug went unreported"
  end

  # LeakSanitizer runs at exit on Linux only, where tasks/sanitized_build.rb
  # turns it off for the suite because Ruby leaves memory for the system to
  # reclaim; this child turns it back on, and suppresses every leak with
  # Ruby's library among the six innermost frames of its allocation, which
  # leaves those of the extensions and the libraries they call. The slow
  # unwinder follows SDL's frames, which keep no frame pointers. A block the
  # test extension forgets shows the check ran. LÖVE's
  # Mouse::getGlobalPosition leaks the array SDL_GetDisplays returns on
  # every call (doc/contributors/upstream/022.md); Lota's does not.
  def test_lsan_finds_no_display_list_leaked_by_the_global_position
    skip "LeakSanitizer runs on Linux only" unless TestHome::LINUX

    output, status = Dir.mktmpdir do |directory|
      suppressions = File.join(directory, "suppressions.txt")
      File.write(suppressions, "leak:libruby.so\n")
      capture2e(
        {
          "ASAN_OPTIONS" => "use_sigaltstack=0:detect_leaks=1:fast_unwind_on_malloc=0:malloc_context_size=6",
          "LSAN_OPTIONS" => "suppressions=#{suppressions}",
        },
        RbConfig.ruby, "-I#{sanitized_lib}", "-I#{File.join(ROOT, 'lib')}", "-e", <<~RUBY
          require "lota_native_test"
          require "lota/native"
          module Lota
            Native::Mouse.open
            100.times { Native::Mouse.global_position }
          end
          LotaNativeTest.forget_a_block
          puts "the calls returned"
        RUBY
      )
    end

    assert_includes output, "the calls returned"
    assert_includes output, "ERROR: LeakSanitizer: detected memory leaks"
    assert_includes output, "forget_a_block"
    refute_includes output, "SDL_GetDisplays"
    refute status.success?
  end

  def test_ubsan_reports_signed_overflow
    output, status = run_bug("LotaNativeTest.add_one(2**31 - 1)")

    assert_ended_by_its_report output, status
    assert_includes output, "runtime error: signed integer overflow: 2147483647 + 1"
    refute_includes output, "the bug went unreported"
  end

  # A Ractor other than the main one runs its Ruby threads M:N, on stacks
  # Ruby switches between itself, whose bounds ASan cannot find, so the
  # sanitized Ruby runs every thread 1:1 (tasks/sanitized_build.rb,
  # ONE_TO_ONE). ASan then reports an overflow there, and nothing else:
  # after the engine has raised in the Ractor, in a block an engine call
  # runs, on the stack and on the heap.
  def test_asan_reports_a_stack_overflow_in_another_ractor
    output, status = run_in_a_ractor("LotaNativeTest.stack_overflow(4)")

    assert_ended_by_its_report output, status
    assert_includes output, "ERROR: AddressSanitizer: stack-buffer-overflow"
    assert_includes output, "stack_overflow"
    refute_includes output, "the bug went unreported"
  end

  def test_asan_reports_a_heap_overflow_in_another_ractor
    output, status = run_in_a_ractor("LotaNativeTest.heap_overflow(4)")

    assert_ended_by_its_report output, status
    assert_includes output, "ERROR: AddressSanitizer: heap-buffer-overflow"
    assert_includes output, "heap_overflow"
    refute_includes output, "the bug went unreported"
  end

  # Runs +bug+ in a Ractor other than the main one, in a child Ruby, after
  # the engine has raised there three times, from inside a block
  # Lota::Native's perform_atomic calls. The child loads the sanitized
  # extensions this process did, and is killed after CHILD_TIMEOUT.
  def run_in_a_ractor(bug)
    ruby_of_its_own("-e", <<~RUBY, timeout: CHILD_TIMEOUT)
      require "lota_native_test"
      require "lota/native"
      Warning[:experimental] = false
      module Lota
        Native::Data.open
        Ractor.new do
          3.times do
            Native::Graphics.open?
          rescue ThreadError
            nil
          end
          Native::Data.new_byte_data_of_size(4).perform_atomic([proc { #{bug} }])
        end.join
      end
      puts "the bug went unreported"
    RUBY
  end

  # Threads share LÖVE's objects as LÖVE's threads do, with no lock beyond
  # LÖVE's, so two Ractors that write and read one ByteData's bytes, and
  # push it through one Channel and pop it again, each through wrappers of
  # its own, while a third collects garbage over and over, leave ASan
  # nothing to report: the design is tested, not only argued.
  def test_ractors_racing_over_one_data_and_one_channel_leave_asan_nothing_to_report
    output, status = ruby_of_its_own("-e", <<~RUBY, timeout: CHILD_TIMEOUT)
      require "lota"
      Warning[:experimental] = false
      module Lota
        %i[Data Thread Timer Event].each { |name| Native.const_get(name).open }
      end
      module Lota
        module Thread
          data = Lota::Data::ByteData.new(64)
          channel = Lota::Thread::Channel.new
          shared = Ractor.make_shareable(Message.carry([data, channel]))
          workers = Array.new(2) do |worker|
            Ractor.new(shared, worker) do |carried, index|
              theirs, queue = Message.receive(carried)
              1_000.times do |step|
                theirs.uint8 = step % 64, index
                theirs.uint8(step % 64)
                queue.push([index, step, theirs])
                queue.pop&.last&.size
              end
              :done
            end
          end
          collector = Ractor.new do
            100.times { GC.start }
            :collected
          end
          p workers.map(&:value), collector.value, data.size, channel.count
          3.times { GC.start }
        end
      end
    RUBY

    assert_predicate status, :success?, output
    assert_equal "[:done, :done]\n:collected\n64\n0\n", output
  end
end
