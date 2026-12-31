# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/at_once"

# Which test files a run of several processes takes on each system, and what
# it hands the pool that runs them.
class AtOnceTest < Minitest::Test
  include TreeHelper

  LINUX = "x86_64-linux"
  MACOS = "arm64-darwin25"
  WINDOWS = "x64-mingw-ucrt"

  # A file that Windows leaves out whole.
  NOT_ON_WINDOWS = "test/tasks/setup_test.rb"

  FILES = [
    "test/a_test.rb",
    "test/unit_test.rb",
    "test/native/readme_games_test.rb",
    "test/tasks/sanitized_suite_test.rb",
    NOT_ON_WINDOWS,
    "test/parity/run_test.rb",
  ].freeze

  # What stands in for TestPool: it records what it was given and answers
  # +passed+.
  class FakePool
    attr_reader :given

    def initialize(passed) = @passed = passed

    def new(**given)
      @given = given
      self
    end

    def run = @passed
  end

  def at_once(platform: LINUX, **)
    AtOnce.new(suite: %w[test/*_test.rb test/native/*_test.rb test/tasks/*_test.rb], units: %w[test/unit_test.rb],
      harness_units: %w[test/parity/run_test.rb], platform:, **)
  end

  def in_test_tree
    in_tree do |root|
      FILES.each { |name| write(root, name) }
      Dir.chdir(root) { yield }
    end
  end

  def test_it_runs_the_suite_but_the_unit_tests_and_the_sanitized_suites_test
    in_test_tree do
      assert_equal ["test/a_test.rb", "test/native/readme_games_test.rb", NOT_ON_WINDOWS], at_once(env: {}).files
    end
  end

  def test_windows_also_leaves_out_the_files_that_cannot_run_there
    in_test_tree do
      assert_equal %w[test/a_test.rb test/native/readme_games_test.rb], at_once(platform: WINDOWS, env: {}).files
    end
  end

  def test_a_run_of_no_file_is_refused
    in_test_tree do
      error = assert_raises(ArgumentError) { at_once(env: { "TEST" => "test/unit_test.rb" }).files }

      assert_equal "test:at_once runs none of the files TEST names", error.message
    end
  end

  def test_the_smoke_tier_runs_its_games_and_the_tests_a_push_changes
    in_test_tree do
      changed = ["test/parity/run_test.rb", "test/unit_test.rb", "test/tasks/sanitized_suite_test.rb", "lib/lota.rb"]

      assert_equal ["test/parity/run_test.rb", *AtOnce::LISTING_TESTS, *AtOnce::SMOKE_TESTS].sort, at_once.smoke_files(changed)
    end
  end

  # A push can add, move, or delete a file and change no test, so these run
  # whatever it changes. Windows leaves out the files it cannot run.
  def test_the_smoke_tier_runs_every_test_that_compares_a_list_with_lotas_files
    %w[test/reference_test.rb test/tasks/release_source_gem_test.rb].each do |path|
      assert_includes at_once(env: {}).smoke_files(["lib/lota/added.rb"]), path
      assert_includes at_once(platform: WINDOWS, env: {}).smoke_files([]), path
    end
    refute_includes at_once(platform: WINDOWS, env: {}).smoke_files([]), "test/native/bundle_test.rb"
  end

  def test_each_system_leaves_out_its_own_tests
    assert_nil at_once.exclude
    assert_equal MacDesktop.leave_out, at_once(platform: MACOS).exclude
    assert_equal WindowsExcluded.at_once, at_once(platform: WINDOWS).exclude
  end

  def test_a_run_hands_the_pool_its_parts_and_asks_nobody_to_step_away
    pool = FakePool.new(true)
    in_test_tree do
      at_once(platform: MACOS, env: {}, pool:, workers: -> (env:) { 3 }).run(%w[test/a_test.rb], name: "test:smoke")
    end

    assert_equal %w[test/a_test.rb], pool.given.fetch(:parts).flat_map(&:files)
    assert_equal 3, pool.given.fetch(:workers)
    assert_empty pool.given.fetch(:displays)
    assert_equal "test:smoke", pool.given.fetch(:name)
    assert_equal "1", pool.given.fetch(:environment).fetch("DESKTOP_INPUT_QUIET")
    assert_equal ["--exclude", MacDesktop.leave_out], pool.given.fetch(:options)
  end

  def test_the_gates_displays_each_get_a_worker
    pool = FakePool.new(true)
    in_test_tree do
      at_once(env: { "LOTA_GATE_DISPLAYS" => ":90 :91" }, pool:).run(%w[test/a_test.rb], name: "test:at_once")
    end

    assert_equal 2, pool.given.fetch(:workers)
    assert_equal %w[:90 :91], pool.given.fetch(:displays)
    assert_empty pool.given.fetch(:options)
  end

  def test_a_run_that_fails_aborts_with_the_name_of_the_task
    in_test_tree do
      run = at_once(env: {}, pool: FakePool.new(false), workers: -> (env:) { 1 })

      _, error = capture_io { assert_raises(SystemExit) { run.run(%w[test/a_test.rb], name: "test:smoke") } }

      assert_equal "❌ test:smoke failed\n", error
    end
  end
end
