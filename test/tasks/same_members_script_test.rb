# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "archive_image"
require "rbconfig"

# .github/phones/same_members.rb, run as CI's phone scripts run it: they
# read its line and its exit status.
class SameMembersScriptTest < Minitest::Test
  include TreeHelper
  include ArchiveImage

  SCRIPT = File.join(ROOT, ".github/phones/same_members.rb")

  def test_it_prints_what_it_found_and_exits_with_whether_they_match
    in_tree do |root|
      one = write_archive(root, "one.a", archive(["a.o", "a"]))
      two = write_archive(root, "two.a", archive(["a.o", "b"]))

      output, status = Open3.capture2e(RbConfig.ruby, SCRIPT, one, one)
      assert_equal ["the same 1 members\n", 0], [output, status.exitstatus]

      output, status = Open3.capture2e(RbConfig.ruby, SCRIPT, one, two)
      assert_equal ["1 of 1 members differ: member 0: a.o (1 bytes) and a.o (1 bytes)\n", 1],
        [output, status.exitstatus]
    end
  end
end
