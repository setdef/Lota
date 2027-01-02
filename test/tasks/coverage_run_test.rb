# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/coverage_run"
require_relative "../../tasks/suite_coverage"

# CoverageRun keeps what a checkout's tests record, and asks SuiteCoverage
# what they missed.
class CoverageRunTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  def test_a_run_starts_with_an_empty_folder_that_each_process_writes_to
    in_tree do |root|
      write(root, "tmp/coverage/records/1.json", "{}")
      environment = {}
      run = CoverageRun.new(root)
      run.start(environment)

      assert_empty Dir.children(File.join(root, "tmp/coverage/records"))
      assert_equal({ "LOTA_COVERAGE_RECORDS" => File.join(root, "tmp/coverage/records") }, environment)
      assert_equal File.join(root, "tmp/coverage/report"), run.report
    end
  end

  def test_the_places_missed_are_those_of_every_file_git_knows
    in_tree do |root|
      write(root, "tmp/coverage/records/1.json", "{}")
      replacing(SuiteCoverage, :known, -> (checkout) { ["the files of #{checkout}"] }) do
        replacing(SuiteCoverage, :missed, -> (records, **options) { [records, options] }) do
          run = CoverageRun.new(root)

          assert_equal [run.records, { files: ["the files of #{root}"], root:, report: run.report }], run.missed
        end
      end
    end
  end

  def test_a_run_that_recorded_nothing_has_no_places
    in_tree do |root|
      error = assert_raises(CoverageRun::NoRecord) { CoverageRun.new(root).missed }

      assert_equal "no test has recorded what it covers; run bundle exec rake coverage", error.message
    end
  end
end
