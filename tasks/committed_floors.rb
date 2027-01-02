# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "coverage_floors"

# The coverage floors of every system before and after a range of commits.
class CommittedFloors
  # The floors' files, one for each system.
  FILES = ".config/coverage/*.yml"

  # [root] The checkout, which has the commits' last floors in it.
  # [range] The commits, as OLD..NEW.
  def initialize(root, range)
    @root = root
    @before, @after = range.split("..", 2)
  end

  # What the commits let the tests miss that they might not before, each a
  # line for a person to read. A system's first floors lift nothing.
  def lifted
    renamed = renames
    Dir.glob(FILES, base: @root).sort.flat_map do |path|
      older, _error, status = Open3.capture3("git", "show", "#{@before}:#{path}", chdir: @root)
      next [] unless status.success?

      CoverageFloors.read(File.join(@root, path)).lifted(CoverageFloors.parse(older), renamed:).map { |line| "#{path}: #{line}" }
    end
  end

  # The old path of each file that the commits rename, by its new one.
  private def renames
    listed, = Open3.capture2("git", "diff", "--find-renames", "--diff-filter=R", "--name-status", "-z", @before, @after,
      chdir: @root)
    listed.split("\0").each_slice(3).to_h { |_, old, new| [new, old] }
  end
end
