# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/coverage_floors"

# CoverageFloors holds each file to the misses it has, and only ever lets
# them go down.
class CoverageFloorsTest < Minitest::Test
  FLOORS = CoverageFloors.new("lib/old.rb" => { "lines" => 2, "branches" => 1 })

  def missed(lines: [], branches: []) = { "lines" => lines, "branches" => branches }

  def test_a_file_that_misses_what_its_floor_allows_passes
    assert_empty FLOORS.problems("lib/old.rb" => missed(lines: [3, 9], branches: ["4 (else)"]))
  end

  def test_a_file_that_misses_more_fails_and_the_problem_says_where
    assert_equal ["lib/old.rb misses lines 3, 9, 12 (2 allowed)", "lib/old.rb misses branches 4 (else), 7 (then) (1 allowed)"],
      FLOORS.problems("lib/old.rb" => missed(lines: [3, 9, 12], branches: ["4 (else)", "7 (then)"]))
  end

  def test_a_file_with_no_floor_may_miss_nothing
    assert_empty FLOORS.problems("lib/new.rb" => missed)
    assert_equal ["lib/new.rb misses lines 5 (0 allowed)"], FLOORS.problems("lib/new.rb" => missed(lines: [5]))
  end

  def test_raising_lowers_each_number_and_never_lifts_one
    raised = FLOORS.raised("lib/old.rb" => missed(lines: [3], branches: ["4 (else)", "7 (then)"]))

    assert_equal CoverageFloors.new("lib/old.rb" => { "lines" => 1, "branches" => 1 }), raised
  end

  def test_raising_adds_no_file
    assert_equal FLOORS, FLOORS.raised("lib/old.rb" => missed(lines: [1, 2], branches: ["1 (then)"]), "lib/new.rb" => missed(lines: [1]))
  end

  def test_raising_drops_a_file_that_misses_nothing_or_is_gone
    assert_equal CoverageFloors.new({}), FLOORS.raised("lib/old.rb" => missed)
    assert_equal CoverageFloors.new({}), FLOORS.raised({})
  end

  def test_a_floor_that_allows_more_than_it_did_is_lifted
    before = CoverageFloors.new("lib/old.rb" => { "lines" => 1, "branches" => 1 })

    assert_equal ["lib/old.rb: from 1 to 2 lines"], FLOORS.lifted(before)
    assert_equal ["lib/old.rb: from 0 to 2 lines", "lib/old.rb: from 0 to 1 branches"],
      FLOORS.lifted(CoverageFloors.new({}))
    assert_empty before.lifted(FLOORS)
  end

  def test_a_file_that_moved_keeps_its_floor
    moved = CoverageFloors.new("lib/moved.rb" => { "lines" => 2, "branches" => 1 })

    assert_empty moved.lifted(FLOORS, renamed: { "lib/moved.rb" => "lib/old.rb" })
  end

  def test_floors_read_back_as_they_were_written
    Dir.mktmpdir do |folder|
      path = File.join(folder, "linux.yml")
      [FLOORS, CoverageFloors.new({})].each do |floors|
        File.write(path, floors.to_s)

        assert_equal floors, CoverageFloors.read(path)
      end
    end
  end

  def test_the_file_is_written_with_the_same_bytes_on_every_system
    Dir.mktmpdir do |folder|
      path = File.join(folder, "floors.yml")

      FLOORS.write(path)

      assert_equal FLOORS.to_s.b, File.binread(path)
      refute_includes File.binread(path), "\r"
    end
  end
end
