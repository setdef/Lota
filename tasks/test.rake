# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "at_once"
require_relative "push_check"
require_relative "test_files"
require_relative "test_suites"

# Clear the default test task created by Minitest::TestTask if it exists
Rake::Task["test"].clear if Rake::Task.task_defined?("test")

# What rake test:at_once and the smoke tier run in several processes at once
# (tasks/at_once.rb).
def at_once = AtOnce.new(suite: TEST_SUITES.fetch(:ruby), units: UNIT_TESTS, harness_units: PARITY_UNITS)

# test:ruby includes a test that runs test:native (test/tasks/sanitized_suite_test.rb),
# so rake test runs both.
desc "Run all tests, test:native among them"
task test: %w[test:ruby]

namespace :test do
  TestFiles::Task.create(:unit) do |t|
    t.test_globs = UNIT_TESTS
    t.test_prelude = UNIT_PRELUDE
  end
  Rake::Task["test:unit"].clear_comments.comment = "Run the unit tests, which build nothing and take seconds"

  desc "Run the tests but the unit tests, in several processes at once"
  task at_once: %w[compile test:at_once:built]

  namespace :at_once do
    # The same, for a caller that has built what they load.
    task(:built) { at_once.run(at_once.files, name: "test:at_once") }
  end

  namespace :smoke do
    # The smoke tier's tests but the unit tests, for rake push_check, which
    # has built what they load.
    task(:built, [:range]) do |_task, args|
      at_once.run(at_once.smoke_files(PushCheck.changes(Dir.pwd, args.fetch(:range))), name: "test:smoke")
    end
  end

  TestFiles::Task.create(:ruby) do |t|
    t.test_globs = TEST_SUITES.fetch(:ruby)
  end
  task ruby: :compile

  namespace :shard do
    RUBY_SHARDS.each do |name, globs|
      TestFiles::Task.create(name) do |t|
        t.test_globs = globs
        t.test_prelude = UNIT_PRELUDE if name == :unit
      end
      task name => :compile unless name == :unit
    end

    PARITY_SHARDS.each do |name, globs|
      TestFiles::Task.create(name) do |t|
        t.test_globs = globs
        # The harness can't run everywhere that rake test does, so nothing
        # may count on what it covers.
        t.unrecorded = true
      end
      task name => %w[compile reference:love]
    end
  end

  TestFiles::Task.create(:parity) do |t|
    t.test_globs = TEST_SUITES.fetch(:parity)
  end
  desc "Run each fixture game in the reference love and in Lota, and compare them frame by frame"
  task parity: %w[compile reference:love]

  desc "Run the native tests against Lota::Native built with ASan and UBSan"
  task native: %w[compile compile:sanitized] do
    command = SANITIZED.command(TestFiles.of(TEST_SUITES.fetch(:native)), load_path: %w[lib test])
    sh(*command) { |passed, status| TestFiles.check(passed, status, command) }
  end

  # The quick gate's tests, in the gate's shards: the native tests and
  # Lövetest, the tasks' tests, the generator's, the parity harness, and a
  # part of the sanitized suite.
  namespace :quick do
    {
      native: [RUBY_SHARDS.fetch(:native), %w[compile]],
      tasks: [RUBY_SHARDS.values_at(:tasks, :rake_tasks).flatten, %w[compile]],
      generator: [RUBY_SHARDS.fetch(:generator), %w[compile]],
      parity: [TEST_SUITES.fetch(:parity), %w[compile reference:love]],
    }.each do |name, (globs, prerequisites)|
      TestFiles::Task.create(name) do |t|
        t.test_globs = globs
        t.extra_args = ["--exclude", QUICK_EXCLUDE]
      end
      task name => prerequisites
    end

    desc "Run a part of the native tests against Lota::Native built with ASan and UBSan"
    task sanitized: %w[compile compile:sanitized] do
      command = SANITIZED.command(TestFiles.of(QUICK_SANITIZED), load_path: %w[lib test])
      sh(*command) { |passed, status| TestFiles.check(passed, status, command) }
    end
  end
end
