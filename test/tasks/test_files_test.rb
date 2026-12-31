# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/test_files"
require_relative "../unit_guard"
require "rake"

# TEST picks the files a test task runs, as Rake's own TestTask documents
# it, and rake test:unit's guard stops a unit test that reaches past Ruby.
class TestFilesTest < Minitest::Test
  include TreeHelper

  def in_test_tree
    in_tree do |root|
      %w[a_test.rb b_test.rb c_test.rb].each { |name| write(root, "test/#{name}") }
      Dir.chdir(root) { yield root }
    end
  end

  def test_without_test_a_task_runs_its_globs
    in_test_tree do
      assert_equal %w[test/a_test.rb test/b_test.rb test/c_test.rb], TestFiles.of(%w[test/*_test.rb], env: {})
      assert_equal %w[test/a_test.rb test/b_test.rb test/c_test.rb], TestFiles.of(%w[test/*_test.rb], env: { "TEST" => "" })
    end
  end

  def test_test_names_files_or_globs_separated_by_commas_in_place_of_the_tasks
    in_test_tree do
      assert_equal %w[test/b_test.rb], TestFiles.of(%w[test/*_test.rb], env: { "TEST" => "test/b_test.rb" })
      assert_equal %w[test/a_test.rb test/c_test.rb],
        TestFiles.of(%w[test/b_test.rb], env: { "TEST" => "test/c_test.rb,test/a*_test.rb" })
    end
  end

  def test_the_smoke_tier_runs_its_own_files_and_the_tests_that_a_push_adds_or_changes
    in_test_tree do
      files = TestFiles.smoke(%w[test/c_test.rb test/gone_test.rb lib/lota.rb], always: %w[test/a_test.rb],
        suites: %w[test/*_test.rb], never: [])

      assert_equal %w[test/a_test.rb test/c_test.rb], files
    end
  end

  def test_the_smoke_tier_never_runs_a_file_that_it_leaves_out
    in_test_tree do
      files = TestFiles.smoke(%w[test/b_test.rb test/c_test.rb], always: %w[test/a_test.rb],
        suites: %w[test/*_test.rb], never: %w[test/b_test.rb])

      assert_equal %w[test/a_test.rb test/c_test.rb], files
    end
  end

  def test_a_name_that_matches_no_file_stops_the_task
    in_test_tree do
      error = assert_raises(ArgumentError) { TestFiles.of(%w[test/*_test.rb], env: { "TEST" => "test/a_test.rb,test/gone_test.rb" }) }
      assert_equal "TEST names no test file: test/gone_test.rb", error.message
    end
  end

  # The command a task runs requires exactly the files TEST names, read
  # as the task runs, so one Rakefile serves every TEST.
  def test_the_command_requires_only_the_files_test_names
    previous = Rake.application
    Rake.application = Rake::Application.new
    task = TestFiles::Task.create(:probe) { |t| t.test_globs = %w[test/*_test.rb] }
    outer = ENV.delete("TEST")
    in_test_tree do
      everything = task.make_test_cmd
      ENV["TEST"] = "test/b_test.rb"
      one = task.make_test_cmd

      assert_equal %w[test/a_test.rb test/b_test.rb test/c_test.rb], everything.scan(%r{test/\w+_test\.rb}).sort
      assert_equal %w[test/b_test.rb], one.scan(%r{test/\w+_test\.rb})
    end
  ensure
    ENV["TEST"] = outer
    Rake.application = previous
  end

  # A test run refuses the message boxes no one can answer: on Linux it
  # loads liblota_dialogs into every program, after a sanitizer's runtime.
  def test_a_linux_run_preloads_the_library_that_refuses_dialogs_after_a_sanitizers_runtime
    in_tree do |root|
      library = write(root, "liblota_dialogs.so")

      assert_equal library, TestFiles.environment(env: {}, library:, linux: true).fetch("LD_PRELOAD")
      assert_equal "libasan.so #{library}",
        TestFiles.environment(env: { "LD_PRELOAD" => "libasan.so" }, library:, linux: true).fetch("LD_PRELOAD")
    end
  end

  def test_a_run_preloads_nothing_before_the_build_or_off_linux
    in_tree do |root|
      library = write(root, "liblota_dialogs.so")

      refute_includes TestFiles.environment(env: {}, library: File.join(root, "missing.so"), linux: true), "LD_PRELOAD"
      refute_includes TestFiles.environment(env: {}, library:, linux: false), "LD_PRELOAD"
    end
  end

  # A run starts without what picked its files, so a test in it that
  # invokes a test task, as sanitized_suite_test.rb invokes test:native, runs
  # that task's files, not the outer run's again, one run inside another.
  def test_a_run_starts_without_the_variables_that_picked_its_tests
    in_tree do |root|
      [true, false].each do |linux|
        environment = TestFiles.environment(env: {}, library: write(root, "liblota_dialogs.so"), linux:)

        %w[TEST TESTOPTS N I X E FILTER].each do |name|
          assert_includes environment, name
          assert_nil environment.fetch(name)
        end
        refute_includes environment, "A"
      end
    end
  end

  # The command that a task the block sets up runs its tests with.
  def command_of_a_task
    previous = Rake.application
    Rake.application = Rake::Application.new
    task = TestFiles::Task.create(:probe) do |t|
      t.test_globs = %w[test/*_test.rb]
      yield t if block_given?
    end
    ran = nil
    task.define_singleton_method(:sh) { |*command, **| ran = command }
    in_test_tree { Rake::Task[:probe].invoke }
    ran
  ensure
    Rake.application = previous
  end

  def test_a_task_runs_its_tests_in_that_environment
    environment, ruby = command_of_a_task.first(2)

    assert_equal TestFiles.environment, environment.except(TestEnd::MARK)
    assert_equal RbConfig.ruby, ruby
  end

  def test_a_run_that_records_what_it_covers_starts_the_recorder
    recorded = { CoverageRecorder::FOLDER => "records", "RUBYOPT" => "-rbundler/setup" }

    assert_equal "-rbundler/setup #{CoverageRecorder::OPTION}", TestFiles.environment(env: recorded, linux: false).fetch("RUBYOPT")
    assert_equal "-rbundler/setup", TestFiles.environment(env: recorded.slice("RUBYOPT"), linux: false).fetch("RUBYOPT")
  end

  def test_an_unrecorded_task_never_records
    environment = command_of_a_task { |task| task.unrecorded = true }.first

    assert_includes environment, CoverageRecorder::FOLDER
    assert_nil environment.fetch(CoverageRecorder::FOLDER)
  end

  def guarded = Object.new.extend(UnitGuard::Kernel)

  def assert_refused(what, &)
    error = assert_raises(UnitGuard::Reached, &)
    assert_includes error.message, "a unit test may not #{what}"
  end

  def test_the_guard_refuses_a_process_a_sleep_and_the_native_extension
    assert_refused("start a process (system)") { guarded.__send__(:system, "true") }
    assert_refused("start a process (`)") { guarded.__send__(:`, "true") }
    assert_refused("sleep") { guarded.__send__(:sleep, 1) }
    assert_refused("load the native extension (lota/native)") { guarded.__send__(:require, "lota/native") }
    assert_refused("load the native extension (lota_native_test)") { guarded.__send__(:require, "lota_native_test") }
    assert_refused("start a process (Process.spawn)") { Module.new.extend(UnitGuard::Process).spawn("true") }
    assert_refused("start a process (IO.popen)") { Module.new.extend(UnitGuard::IO).popen("true") }
  end

  def test_the_guard_lets_ruby_load_what_is_not_native
    guarded.__send__(:require, "json")
    assert defined?(JSON)
    refute_match UnitGuard::NATIVE, "lota/native_gem"
    assert_match UnitGuard::NATIVE, "/lib/lota/native.bundle"
  end
end
