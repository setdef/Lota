# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/windows_test_run"

# WindowsTestRun turns the flags of the Windows checks' tests into the files
# and tests a run has, and says whether it records what they cover.
class WindowsTestRunTest < Minitest::Test
  DESKTOP = WindowsDesktop.files.first
  SUITE = ["test/tasks/unit_test.rb", "test/tasks/rake_test.rb", "test/lua_test.rb", DESKTOP].freeze

  def files(*flags) = WindowsTestRun.new(flags).files(SUITE, units: %w[test/tasks/unit_test.rb], excluded: %w[test/tasks/])

  def options(*flags) = WindowsTestRun.new(flags).options("/quick/")

  def test_it_runs_what_isnt_left_out_and_every_unit_test
    assert_equal ["test/lua_test.rb", DESKTOP, "test/tasks/unit_test.rb"].sort, files
    assert_equal files, files("--shared")
  end

  def test_a_run_of_the_desktops_tests_has_only_their_files
    assert_equal [DESKTOP], files("--desktop")
  end

  def test_the_flags_choose_the_tests_by_name
    left = WindowsExcluded.leave_out
    quick = WindowsExcluded.leave_out("/quick/")

    assert_equal ["--exclude", left], options
    assert_equal ["--exclude", quick], options("--quick")
    assert_equal ["--exclude", WindowsDesktop.leave_out(left)], options("--shared")
    assert_equal ["--exclude", WindowsDesktop.leave_out(quick)], options("--quick", "--shared")
    assert_equal ["--include", WindowsDesktop.only, "--exclude", left], options("--desktop")
    assert_equal ["--include", WindowsDesktop.only, "--exclude", quick], options("--quick", "--desktop")
  end

  def test_only_a_run_with_all_that_a_push_runs_records_and_checks_what_it_covers
    [[], %w[--shared]].each do |flags|
      run = WindowsTestRun.new(flags)
      assert_equal [%w[coverage:record], %w[coverage:check]], [run.before, run.after]
    end
    [%w[--quick], %w[--desktop], %w[--quick --shared]].each do |flags|
      run = WindowsTestRun.new(flags)
      assert_empty run.before + run.after
    end
  end

  def test_other_flags_or_two_sets_of_tests_at_once_are_refused
    [%w[--slow], %w[--quick --quick], %w[--shared --desktop]].each do |flags|
      error = assert_raises(ArgumentError) { WindowsTestRun.new(flags) }
      assert_match(/\Atests takes LOGS/, error.message)
    end
  end
end
