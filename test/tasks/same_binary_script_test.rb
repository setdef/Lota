# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/outside_bundle"
require "rbconfig"

# tasks/same_binary.rb, run as CI's phone scripts run it. They read its
# output and its exit status.
class SameBinaryScriptTest < Minitest::Test
  include TreeHelper

  # Only a Mac has codesign, and nothing on this PATH does.
  def test_a_comparison_that_cannot_be_made_is_no_match
    in_tree do |root|
      one = write(root, "one")
      output, status = OutsideBundle.new.run do
        environment = { "PATH" => root, "RUBYOPT" => CoverageRecorder.rubyopt(nil) }
        Open3.capture2e(environment, RbConfig.ruby, File.join(ROOT, "tasks/same_binary.rb"), one, one)
      end

      assert_equal 1, status.exitstatus
      assert_includes output, "codesign"
      refute_includes output, "the same code and data"
    end
  end
end
