# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/committed_floors"

# CommittedFloors reads the floors of a real repository's commits.
class CommittedFloorsTest < Minitest::Test
  include TreeHelper

  LINUX = ".config/coverage/linux.yml"

  # What the second of two commits lifts, in a repository whose first has
  # the floors +before+, if any, and whose second has +after+ and renames
  # b.rb to c.rb. Floors are, by path, the counts of lines and branches.
  def lifted(before, after)
    in_tree do |root|
      run!(root, "git", "init", "--quiet")
      write(root, "b.rb", "puts 1\n")
      commit(root, before)
      File.rename(File.join(root, "b.rb"), File.join(root, "c.rb"))
      commit(root, after)
      return CommittedFloors.new(root, "HEAD^..HEAD").lifted
    end
  end

  def commit(root, allowed)
    floors = allowed&.transform_values { |lines, branches| { "lines" => lines, "branches" => branches } }
    write(root, LINUX, CoverageFloors.new(floors).to_s) if floors
    run!(root, "git", "add", "--all")
    run!(root, "git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m", "test: floors")
  end

  def test_a_floor_that_goes_down_or_stays_lifts_nothing
    assert_empty lifted({ "a.rb" => [2, 1] }, { "a.rb" => [1, 1] })
  end

  def test_a_floor_that_goes_up_is_listed_with_its_systems_file
    assert_equal ["#{LINUX}: a.rb: from 1 to 2 lines"], lifted({ "a.rb" => [1, 1] }, { "a.rb" => [2, 1] })
  end

  def test_a_file_that_was_renamed_keeps_its_floor
    assert_empty lifted({ "b.rb" => [2, 1] }, { "c.rb" => [2, 1] })
  end

  def test_a_systems_first_floors_lift_nothing
    assert_empty lifted(nil, { "a.rb" => [2, 1] })
  end
end
