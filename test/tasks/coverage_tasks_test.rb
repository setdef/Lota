# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/committed_floors"
require_relative "../../tasks/coverage_floors"
require_relative "../../tasks/coverage_run"

# The tasks of tasks/coverage.rake, over a run of the tests that a test
# makes up. Never let one start COVERAGE itself: where the suite runs under
# rake coverage, that would delete what it has recorded.
class CoverageTasksTest < Minitest::Test
  include RakeFile

  rake_file "tasks/coverage.rake"

  # Runs the block while the recorded run missed +places+, by path the
  # numbers of its lines and branches.
  def missing(places, &)
    replacing(COVERAGE, :missed, -> { places.transform_values { |lines, branches| { "lines" => lines, "branches" => branches } } }, &)
  end

  # Runs the block while the system's floors are +allowed+, by path the
  # counts of lines and branches.
  def allowing(allowed, &)
    floors = floors(allowed)
    replacing(CoverageFloors, :read, -> (_) { floors }, &)
  end

  def floors(allowed)
    CoverageFloors.new(allowed.transform_values { |lines, branches| { "lines" => lines, "branches" => branches } })
  end

  def test_record_starts_a_run_in_rakes_environment
    started = []
    replacing(COVERAGE, :start, -> (environment) { started << environment }) { run_task("coverage:record") }

    assert_equal [ENV], started
  end

  def test_check_passes_a_run_that_misses_no_more_than_the_floors_allow
    missing("a.rb" => [[1, 2], []]) do
      allowing("a.rb" => [2, 0]) do
        out, = run_task("coverage:check")

        assert_equal "coverage: no file misses more than its floor allows\n", out
      end
    end
  end

  def test_check_lists_what_a_run_misses_beyond_the_floors
    missing("a.rb" => [[1, 2], []]) do
      allowing("a.rb" => [1, 0]) do
        said = abort_of("coverage:check")

        assert_includes said, "a.rb misses lines 1, 2 (1 allowed)"
        assert_includes said, "#{COVERAGE.report}/index.html shows them all."
      end
    end
  end

  def test_check_says_that_no_run_was_recorded
    replacing(COVERAGE, :missed, -> { raise CoverageRun::NoRecord, "nothing" }) do
      assert_equal "❌ coverage: nothing\n", abort_of("coverage:check")
    end
  end

  def test_report_lists_the_files_that_miss_the_most_first_and_none_that_misses_nothing
    missing("b.rb" => [[1], []], "a.rb" => [[2], []], "none.rb" => [[], []], "most.rb" => [[1, 2], ["2 (else)"]]) do
      out, = run_task("coverage:report")

      assert_equal "most.rb: 2 lines, 1 branches\na.rb: 1 lines, 0 branches\nb.rb: 1 lines, 0 branches\n", out
    end
  end

  def test_raise_writes_what_the_run_misses_as_the_floors
    written = []
    raised = floors("a.rb" => [1, 0])
    raised.define_singleton_method(:write) { |path| written << path }
    lowered = Object.new
    lowered.define_singleton_method(:raised) { |missed| written << missed; raised }
    missing("a.rb" => [[1], []]) do
      replacing(CoverageFloors, :read, -> (_) { lowered }) do
        out, = run_task("coverage:raise")

        assert_equal "coverage: wrote #{COVERAGE_FLOORS}\n", out
      end
    end

    assert_equal [{ "a.rb" => { "lines" => [1], "branches" => [] } }, COVERAGE_FLOORS], written
  end

  # Runs the block while commits lift +lines+ of the floors.
  def lifting(lines, &)
    ranges = @ranges = []
    replacing(CommittedFloors, :new, -> (root, range) { ranges << [root, range]; Data.define(:lifted).new(lines) }, &)
  end

  def test_floors_passes_commits_that_lift_none
    lifting([]) do
      out, = run_task("coverage:floors", "a..b")

      assert_equal "coverage: no floor allows more than it did\n", out
    end

    assert_equal [[Dir.pwd, "a..b"]], @ranges
  end

  def test_floors_fails_commits_that_let_a_file_miss_more
    lifting(["a.rb: from 1 to 2 lines"]) do
      assert_includes abort_of("coverage:floors", "a..b"),
        "the floors only ever allow fewer misses:\n  a.rb: from 1 to 2 lines\n"
    end
  end

  def test_floors_checks_the_unpushed_commits_unless_it_is_given_a_range
    replacing(RakeFile::MAIN, :red_before_green_range, -> { "the..unpushed" }) do
      lifting([]) { run_task("coverage:floors") }
    end

    assert_equal [[Dir.pwd, "the..unpushed"]], @ranges
  end
end
