# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../test_slice"
require_relative "../../tasks/test_pool"

# TestPool decides which processes run the test files, in which order, and
# how many at once, and TestSlice which tests of a file each one runs.
class TestPoolTest < Minitest::Test
  SIZES = { "test/small_test.rb" => 10, "test/large_test.rb" => 90, "test/slow_test.rb" => 20, "test/tiny_test.rb" => 1 }.freeze

  def parts(slices = {}, workers: 1) = TestPool.parts(SIZES.keys, slices:, workers:, size: SIZES.method(:fetch))

  def test_the_slices_of_a_slow_file_start_first_and_then_the_largest_file
    assert_equal ["test/slow_test.rb (1 of 2)", "test/slow_test.rb (2 of 2)", "test/large_test.rb", "test/small_test.rb", "test/tiny_test.rb"],
      parts({ "test/slow_test.rb" => 2 }).map(&:to_s)
  end

  def test_the_files_go_to_batches_of_about_the_same_size_each_once
    many = (1..40).to_h { |number| ["test/number#{number}_test.rb", number] }
    batches = TestPool.parts(many.keys, slices: {}, workers: 2, size: many.method(:fetch)).map(&:files)

    assert_equal 2 * TestPool::BATCHES, batches.size
    assert_equal many.keys.sort, batches.flatten.sort
    totals = batches.map { |batch| batch.sum(&many) }

    assert_operator totals.max - totals.min, :<=, totals.max / 10
  end

  def test_a_slice_runs_its_file_after_choosing_its_tests_and_a_batch_all_of_its_files
    slice = parts({ "test/slow_test.rb" => 2 }).fetch(1)
    batch = TestPool::Part.new(files: %w[test/a_test.rb test/b_test.rb])

    assert_equal 'require "test_slice"; TestSlice.install(2, 2); require "./test/slow_test.rb"', slice.program
    assert_equal 'require "./test/a_test.rb"; require "./test/b_test.rb"', batch.program
    assert_equal "test/a_test.rb test/b_test.rb", batch.to_s
  end

  def test_each_process_keeps_quiet_and_draws_in_software_on_one_thread
    assert_equal({ "DESKTOP_INPUT_QUIET" => "1", "LP_NUM_THREADS" => "1" }, TestPool.environment(env: {}))
    assert_equal "0", TestPool.environment(env: { "LP_NUM_THREADS" => "0" }).fetch("LP_NUM_THREADS")
  end

  def workers(env: {}, cores: 8, memory: 64 * TestPool::MEMORY) = TestPool.workers(env:, cores:, memory:)

  def test_as_many_run_at_once_as_the_cores_and_the_memory_leave_room_for
    assert_equal 8, workers
    assert_equal 3, workers(memory: (3 * TestPool::MEMORY) + 1)
    assert_equal 1, workers(memory: 1)
    assert_equal 8, workers(memory: nil)
    assert_equal TestPool::MOST, workers(cores: 128)
  end

  def test_lota_jobs_says_how_many_run_at_once
    assert_equal 5, workers(env: { "LOTA_JOBS" => "5" })
  end

  def test_workers_without_a_display_each_are_refused
    error = assert_raises(ArgumentError) { TestPool.new(parts: [], workers: 2, displays: %w[:300]) }

    assert_equal "2 workers need a display each, and there are 1", error.message
  end

  NAMES = %w[test_e test_a test_d test_b test_c].freeze

  def test_the_slices_of_a_class_hold_each_test_once_and_part_neighbors
    assert_equal %w[test_a test_d], TestSlice.of(NAMES, 1, 3)
    assert_equal %w[test_b test_e], TestSlice.of(NAMES, 2, 3)
    assert_equal %w[test_c], TestSlice.of(NAMES, 3, 3)
    assert_empty TestSlice.of(%w[test_a], 2, 3)
  end

  # Minitest's own choice, by --exclude and --include, still counts.
  def test_a_slice_runs_only_what_minitest_would_run
    tests = Class.new do
      def self.runnable_methods = NAMES
      def self.filter_runnable_methods(_options = {}) = NAMES - %w[test_d]
      singleton_class.prepend(TestSlice.new(1, 3))
    end

    assert_equal %w[test_a], tests.filter_runnable_methods
  end
end
