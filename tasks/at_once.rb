# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "mac_desktop"
require_relative "test_files"
require_relative "test_pool"
require_relative "windows_excluded"

# The run of test files in several processes at once that rake test:at_once
# and the smoke tier's rake test:smoke:built make: which files it takes on
# this system, which of their tests it leaves out, and what it hands
# TestPool.
class AtOnce
  # The test files that the checks before a push run beside the unit tests and
  # the test files that the push adds or changes (tasks/push_check.rb): they
  # show that Lota loads, opens a window, and runs a game. The README's games
  # do, through the lota program. A file goes here only if the checks still
  # take about a minute with it.
  SMOKE_TESTS = %w[test/native/readme_games_test.rb].freeze

  # The files no such run takes. test/tasks/rake_tasks_test.rb runs Lota's
  # Rake tasks, the sanitized suite among them, for minutes.
  LEAVES_OUT = %w[test/tasks/rake_tasks_test.rb].freeze

  # The files whose tests would keep one process running after the others end,
  # and how many processes share each.
  SLICES = {
    "test/native/lota_run_test.rb" => 14,
    "test/native/thread_module_test.rb" => 3,
    "test/fuse_test.rb" => 6,
    "test/tasks/native_gem_test.rb" => 3,
  }.freeze

  # [suite] The globs of the files that rake test runs.
  # [units] The unit tests, which rake test:unit runs instead.
  # [harness_units] The parity harness's unit tests, which the smoke tier
  #                 runs when a push changes them.
  # [env] The environment: TEST, LOTA_GATE_DISPLAYS, and LOTA_JOBS.
  # [platform] RUBY_PLATFORM.
  # [pool] What runs the files, a TestPool.
  # [workers] Answers how many processes run at once without displays.
  def initialize(suite:, units:, harness_units:, env: ENV, platform: RUBY_PLATFORM, pool: TestPool,
    workers: TestPool.method(:workers)
  )
    @suite = suite
    @units = units
    @harness_units = harness_units
    @env = env
    @platform = platform
    @pool = pool
    @workers = workers
  end

  # The files rake test:at_once runs: those TEST names, else the suite's,
  # without those no such run takes.
  def files
    found = TestFiles.of(@suite, env: @env) - never
    raise ArgumentError, "test:at_once runs none of the files TEST names" if found.empty?

    found
  end

  # The files the checks before a push run beside the unit tests, when the
  # push changes +changed+.
  def smoke_files(changed) = TestFiles.smoke(changed, always: SMOKE_TESTS, suites: @suite + @harness_units, never:)

  # Minitest's --exclude pattern for the tests that need the desktop to
  # themselves, which such a run leaves to CI, and on Windows those that don't
  # run there. nil on Linux, where each process has a display.
  def exclude
    { /darwin/ => MacDesktop.method(:leave_out), /mingw/ => WindowsExcluded.method(:at_once) }
      .find { |system, _| @platform.match?(system) }&.last&.call
  end

  # Runs +files+, and aborts when a test fails. +name+ is the task that runs
  # them.
  def run(files, name:)
    displays = @env.fetch("LOTA_GATE_DISPLAYS", "").split
    workers = displays.empty? ? @workers.call(env: @env) : displays.size
    # Nothing the tests do then asks the person at the computer to step away.
    environment = TestFiles.environment(env: @env).merge("DESKTOP_INPUT_QUIET" => "1")
    passed = @pool.new(parts: TestPool.parts(files, slices: SLICES, workers:), workers:, displays:, environment:, name:,
      options: exclude ? ["--exclude", exclude] : []).run
    abort "❌ #{name} failed" unless passed
  end

  # The files that no such run takes on this system.
  private def never
    never = @units + LEAVES_OUT
    @platform.match?(/mingw/) ? never + WindowsExcluded::FILES.keys : never
  end
end
