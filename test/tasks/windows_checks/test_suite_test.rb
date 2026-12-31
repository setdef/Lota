# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/windows_checks/test_suite"
require "stringio"

# How the Windows checks run the suite, and what they make of each file of
# tests. Stand-ins answer for the files' processes and for Rake.
class WindowsTestSuiteTest < Minitest::Test
  include TreeHelper

  Status = Struct.new(:success?) do
    def inspect = "exit #{success? ? 0 : 1}"
  end

  SKIPPED = "  1) Skipped:\nFontTest#test_b [test/native/font_test.rb:7]:\nno font\n"
  PASSED = "FontTest#test_a = 0.01 s = .\n#{SKIPPED}\n2 runs, 3 assertions, 0 failures, 0 errors, 1 skips\n".freeze

  # Processes of which each prints +printed+, takes +seconds+, and ends with
  # +status+, or by taskkill.
  Processes = Struct.new(:printed, :status, :seconds, :now, :spawned, :killed) do
    def spawn(*command, **options)
      self.spawned = [command, options]
      File.binwrite(options.fetch(:out), printed)
      7
    end

    def clock_gettime(_clock) = now
    def detach(_pid) = self
    def value = status

    def join(limit)
      self.now += [seconds, limit].min
      self if seconds <= limit
    end

    def system(*command, **_options) = self.killed = command
  end

  def run_file(printed, passed: true, seconds: 4, environment: {})
    in_tree do |root|
      @processes = Processes.new(printed, Status.new(passed), seconds, 100)
      WindowsChecks::TestFileRun.of("test/native/font_test.rb", log: File.join(root, "font.log"), options: %w[--exclude /x/],
        environment:, processes: @processes, commands: @processes)
    end
  end

  def test_a_file_whose_tests_pass_or_skip_passes
    run = run_file(PASSED.gsub("\n", "\r\n"))

    assert_predicate run, :passed?
    assert_equal ["test/native/font_test.rb: FontTest#test_b [test/native/font_test.rb:7]: no font"], run.skips
    assert_equal "== test/native/font_test.rb: passed in 4s, 2 runs, 3 assertions, 0 failures, 0 errors, 1 skips\n", run.to_s
    assert_nil @processes.killed
  end

  def test_a_file_runs_in_a_ruby_that_finds_lota_and_is_recorded_where_the_tests_are
    folder = { CoverageRecorder::FOLDER => "records", "RUBYOPT" => "-W0" }
    run_file(PASSED, environment: folder)
    (variables, *command), options = @processes.spawned

    assert_equal "-W0 #{CoverageRecorder::OPTION}", variables.fetch("RUBYOPT")
    assert_equal File.join(ROOT, "lib"), variables.fetch("RUBYLIB")
    assert_equal %w[test/native/font_test.rb --verbose --exclude /x/], command.last(4)
    assert_equal ROOT, options.fetch(:chdir)
  end

  # The last fails as a Ruby that crashes or exits before its tests end.
  def test_a_failure_an_error_another_status_or_no_summary_fails_a_file
    [
      [PASSED.sub("0 failures", "1 failures"), true],
      [PASSED.sub("0 errors", "10 errors"), true],
      [PASSED, false],
      ["FontTest#test_a = ", true],
    ].each do |printed, passed|
      run = run_file(printed, passed:)

      refute_predicate run, :passed?, printed
      assert run.to_s.end_with?(printed), run.to_s
    end
    assert_match(/FAILED in 4s, exit 0$/, run_file("FontTest#test_a = ").to_s)
  end

  def test_a_file_that_fails_shows_the_end_of_what_it_printed
    lines = run_file((1..100).map { |number| "line #{number}\n" }.join, passed: false).to_s.lines

    assert_equal ["line 41\n", "line 100\n"], lines.values_at(1, -1)
    assert_equal 61, lines.size
  end

  # taskkill ends the process, so a status comes, but not its own.
  def test_a_file_past_its_time_is_ended_with_all_it_started_and_fails
    run = run_file(PASSED, seconds: WindowsChecks::TestFileRun::BUDGET + 1)

    assert_equal %w[taskkill /T /F /PID 7], @processes.killed
    refute_predicate run, :passed?
    assert_nil run.status
    assert_match(/FAILED in 900s/, run.to_s)
    assert_match(/FAILED in 900s, out of time$/, run_file("", seconds: 1000).to_s)
  end

  Tasks = Struct.new(:calls) do
    def load(*names) = calls << [:load, *names]
    def run(name) = calls << name
  end

  FONT = "test/native/font_test.rb"
  LUA = "test/lua_test.rb"
  LEFT_OUT = WindowsExcluded::FILES.keys.first

  # Runs a suite of FONT, LUA, and a file that Windows leaves out, of which
  # +failing+ fail.
  def run_suite(*flags, failing: [], suite: [LEFT_OUT, FONT, LUA], environment: {})
    @tasks = Tasks.new([])
    @ran = {}
    runner = lambda do |file, log:, options:|
      @ran[file] = [log, options]
      printed = (file == FONT) ? PASSED : PASSED.sub(SKIPPED, "")
      WindowsChecks::TestFileRun.new(file:, printed:, status: Status.new(!failing.include?(file)), seconds: 2.4)
    end
    in_tree do |root|
      @logs = File.join(root, "logs")
      WindowsChecks::TestSuite.new(@logs, *flags, suite:, environment:, runner:, tasks: @tasks, out: @out = StringIO.new).run
    end
  end

  def test_it_runs_each_file_that_windows_can_with_the_plans_options_and_keeps_its_log
    run_suite("--quick")

    assert_equal [LUA, FONT], @ran.keys
    assert_equal [File.join(@logs, "test-native-font_test.log"), WindowsTestRun.new(%w[--quick]).options(QUICK_EXCLUDE)], @ran.fetch(FONT)
    assert_equal [[:load, "coverage"]], @tasks.calls
  end

  def test_a_whole_run_records_what_it_covers_and_checks_it_once_every_file_passed
    run_suite

    assert_equal [[:load, "coverage"], "coverage:record", "coverage:check"], @tasks.calls
  end

  def test_a_file_that_fails_fails_the_run_which_checks_no_coverage
    error = assert_raises(WindowsChecks::Failure) { run_suite(failing: [LUA]) }

    assert_equal "1 of 2 test files failed: #{LUA}", error.message
    assert_equal [LUA, FONT], @ran.keys
    refute_includes @tasks.calls, "coverage:check"
  end

  def test_a_run_of_no_file_fails
    assert_match(/no file of tests/, assert_raises(WindowsChecks::Failure) { run_suite(suite: [LEFT_OUT]) }.message)
  end

  def test_the_report_goes_to_the_jobs_summary_too_with_what_was_skipped_and_why
    Dir.mktmpdir do |folder|
      summary = File.join(folder, "summary.md")
      File.write(summary, "before\n")
      assert_raises(WindowsChecks::Failure) { run_suite(failing: [LUA], environment: { "GITHUB_STEP_SUMMARY" => summary }) }
      report = File.read(summary)

      assert report.start_with?("before\n| File | Result |"), report
      assert_includes report, "| #{LUA} | failed | 2 | 2 runs, 3 assertions, 0 failures, 0 errors, 1 skips |\n"
      assert_includes report, "| #{FONT} | passed | 2 |"
      assert report.end_with?("Skipped:\n- #{FONT}: FontTest#test_b [test/native/font_test.rb:7]: no font\n"), report
      assert_includes @out.string, report.delete_prefix("before\n")
      assert_includes @out.string, WindowsExcluded.report.first
    end
  end
end
