# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "../test_suites"
require_relative "../windows_test_run"
require_relative "rake_tasks"
require_relative "test_file_run"

module WindowsChecks
  # Runs the files of rake test's suite one after another, but for what
  # WindowsExcluded names, and what the flags leave out (WindowsTestRun).
  class TestSuite
    # [logs] The folder that gets what each file printed.
    # [flags] WindowsTestRun's.
    # [suite] The files, relative to the checkout.
    # [environment] What has the path of the job's summary on GitHub.
    # [runner] Runs a file, as TestFileRun.of does.
    def initialize(logs, *flags, suite: Dir.glob(TEST_SUITES.fetch(:ruby), base: ROOT), environment: ENV,
      runner: TestFileRun.method(:of), tasks: RakeTasks, out: $stdout
    )
      @logs = File.expand_path(logs)
      @plan = WindowsTestRun.new(flags)
      @suite = suite
      @environment = environment
      @runner = runner
      @tasks = tasks
      @out = out
    end

    def run
      FileUtils.mkdir_p(@logs)
      @tasks.load("coverage")
      @plan.before.each { |name| @tasks.run(name) }
      runs = @plan.files(@suite, units: UNIT_TESTS, excluded: WindowsExcluded::FILES.keys).map { |file| attempt(file) }
      raise Failure, "there is no file of tests to run" if runs.empty?

      report(runs)
      failed = runs.reject(&:passed?).map(&:file)
      raise Failure, "#{failed.size} of #{runs.size} test files failed: #{failed.join(', ')}" if failed.any?

      @plan.after.each { |name| @tasks.run(name) }
    end

    private def attempt(file)
      log = File.join(@logs, "#{file.delete_suffix('.rb').tr('/', '-')}.log")
      @runner.call(file, log:, options: @plan.options(QUICK_EXCLUDE)).tap { |run| @out.puts run }
    end

    # Each file's result and each test's that skipped, in the job's summary
    # on GitHub too, and what never runs on Windows.
    private def report(runs)
      rows = runs.map { |run| "| #{run.file} | #{run.passed? ? 'passed' : 'failed'} | #{run.seconds.round} | #{run.ending} |" }
      skips = runs.flat_map(&:skips).map { |skip| "- #{skip}" }
      text = ["| File | Result | Seconds | Summary |", "| --- | --- | --- | --- |", *rows, "", "Skipped:", *skips].join("\n")
      @out.puts text, WindowsExcluded.report
      summary = @environment.fetch("GITHUB_STEP_SUMMARY", nil)
      File.write(summary, "#{text}\n", mode: "a") if summary
    end
  end
end
