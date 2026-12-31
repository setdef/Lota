# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "minitest/test_task"
require "shellwords"
require "tmpdir"
require_relative "test_end"
require_relative "../test/coverage_recorder"

# Which test files a test task runs. TEST, as Rake's own TestTask reads
# it, names files or globs, separated by commas, to run in place of the
# task's own; Minitest's TestTask, which Lota's test tasks are, never
# reads it, so without this rake test TEST=one_test.rb would run every
# test. A name that matches no file stops the task, rather than run
# nothing and pass.
module TestFiles
  def self.of(globs, env: ENV)
    named = env.fetch("TEST", "").split(",")
    return Dir[*globs].sort if named.empty?

    missing = named.select { |name| Dir[name].empty? }
    raise ArgumentError, "TEST names no test file: #{missing.join(', ')}" unless missing.empty?

    Dir[*named].sort
  end

  # The files of the smoke tier's run: +always+, and those among +changed+
  # that the globs +suites+ name, but none in +never+.
  def self.smoke(changed, always:, suites:, never:) = ((always | (changed & Dir[*suites])) - never).sort

  # The library that refuses the message boxes a test run shows
  # (ext/lota/native_test/answer_dialogs_linux.cpp). SDL shows a dialog
  # with zenity or a window of its own and waits for a button no one in an
  # unattended run can press, so a test whose game fails to start would
  # hold the run until its timeout. The build puts it beside the extensions.
  DIALOGS = File.expand_path("../tmp/engine/build/lib/liblota_dialogs.so", __dir__)

  # The variables that pick which tests a run runs: TEST above, and those
  # Minitest's TestTask reads (minitest/test_task.rb, make_test_cmd). A
  # task reads them as it starts its run, so the run itself starts without
  # them. A test that invokes a test task in its own process, as
  # test/tasks/rake_tasks_test.rb invokes test:native, would otherwise run
  # the files the outer run was told to: rake test:ruby
  # TEST=test/tasks/rake_tasks_test.rb ran that file again in test:native,
  # whose run ran it again, one process inside another, without end. A,
  # Minitest's options, still reaches the run, so A=--verbose names each
  # test of a nested run as well.
  SELECTION = %w[TEST TESTOPTS N I X E FILTER].to_h { |name| [name, nil] }.freeze

  # The environment a test run starts in: without SELECTION, and on Linux,
  # once the build has made DIALOGS, with the library loaded into the run
  # first, after whatever +env+ already preloads (a sanitizer's runtime has
  # to come first), so every program the tests start inherits it. On macOS
  # and Windows a library loaded into every program would reach the
  # system's programs too, which may not load it, so the test extension
  # refuses dialogs in the Ruby processes that load it instead
  # (test/dialog_guard.rb). Where +env+ says to, the run records what it
  # covers (test/coverage_recorder.rb).
  def self.environment(env: ENV, library: DIALOGS, linux: RUBY_PLATFORM.include?("linux"))
    recorded = SELECTION.merge("RUBYOPT" => CoverageRecorder.rubyopt(env["RUBYOPT"], env:))
    return recorded unless linux && File.exist?(library)

    recorded.merge("LD_PRELOAD" => [env.fetch("LD_PRELOAD", nil), library].compact.reject(&:empty?).join(" "))
  end

  # Fails as Rake's +sh+ fails when a test run, +command+, did not pass,
  # but says which signal ended a run that a signal ended, and that a run
  # exited with status 0 before its tests ended (TestEnd). Rake's own
  # message gives only the exit status, which such a run has none of, so
  # it read "Command failed with status ()" whether the kernel's
  # out-of-memory killer ended the run (SIGKILL) or the run crashed where
  # Ruby could not report it. Pass it to +sh+ as its block.
  def self.check(passed, status, command)
    return if passed

    shown = command.flat_map { |word| word.is_a?(Hash) ? word.map { |name, value| "#{name}=#{value}" } : word }.join(" ")
    signal = status.termsig if status.respond_to?(:termsig)
    raise "Command was ended by SIG#{Signal.signame(signal)} (signal #{signal}): [#{shown}]" if signal

    raise "Command exited with status 0 before its tests ended: [#{shown}]" if status.success?

    raise "Command failed with status (#{status.exitstatus}): [#{shown}]"
  end

  # A Minitest::TestTask that runs the files TEST names, when it names
  # any. It reads TEST when it runs, not when the Rakefile loads. It runs
  # them in the environment above, which Minitest's own task, that calls
  # Rake's +ruby+, cannot give a program, and fails as TestFiles.check
  # says, also when they never got to their end (TestEnd).
  class Task < Minitest::TestTask
    # True for tests whose coverage never counts, even in a run that records
    # it.
    attr_accessor :unrecorded

    def define
      self.test_prelude = [TestEnd::PROGRAM, test_prelude].compact.join("; ")
      super
      defined = task(name)
      defined.clear_actions
      defined.enhance do
        environment = TestFiles.environment
        environment = environment.merge(CoverageRecorder::FOLDER => nil) if unrecorded
        Dir.mktmpdir("lota-test-end-") do |folder|
          test_end = TestEnd.new(File.join(folder, "end"))
          command = [environment.merge(test_end.environment), RbConfig.ruby, *Shellwords.split(make_test_cmd)]
          sh(*command, verbose:) { |passed, status| TestFiles.check(passed && test_end.reached?, status, command) }
        end
      end
    end

    def make_test_cmd(**option)
      super(**option, path: option.fetch(:path) { TestFiles.of(test_globs) })
    end
  end
end
