# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/reuse_lint"

# ReuseLint::Report reads what the REUSE tool found from its JSON, here as
# the tool writes it (test/tasks/reuse_lint_test.rb runs the tool).
class ReuseReportTest < Minitest::Test
  # A report on a copy at /copy with +problems+, each kind the tool lists,
  # and +files+, the license expressions of each file.
  def report(problems: {}, files: {}, compliant: false)
    listed = files.map do |path, expressions|
      { "path" => path, "spdx_expressions" => expressions.map { |value, valid| { "value" => value, "is_valid" => valid } } }
    end
    summary = { "compliant" => compliant, "files_total" => files.size }
    ReuseLint::Report.new(root: "/copy", report: { "non_compliant" => problems, "files" => listed, "summary" => summary })
  end

  def test_a_project_that_complies_has_no_problems
    found = report(files: { "game.rb" => { "MIT" => true } }, problems: { "bad_licenses" => {} }, compliant: true)

    assert_predicate found, :compliant?
    assert_equal 1, found.files
    assert_empty found.problems
  end

  def test_each_problem_names_what_it_is_about
    found = report(problems: { "unused_licenses" => ["MIT"], "missing_licenses" => { "GPL-2.0-only" => ["/copy/game.rb"] } })

    refute_predicate found, :compliant?
    assert_equal ["unused_licenses: MIT", "missing_licenses: GPL-2.0-only"], found.problems
  end

  def test_a_license_that_cannot_be_read_is_a_problem_of_its_file
    found = report(files: { "bin/lock" => { "MIT" => true, 'MIT"' => false } })

    assert_equal ['invalid_expression: MIT" in bin/lock'], found.problems
  end

  def test_a_file_without_a_copyright_or_a_license_is_missing_it_once
    problems = { "missing_copyright_info" => ["/copy/b.txt", "/copy/a.txt"], "missing_licensing_info" => ["/copy/b.txt"] }

    assert_equal %w[a.txt b.txt], report(problems:).missing
  end

  # On Windows the tool lists a file in full with backslashes, and the copy's
  # own path has slashes.
  def test_a_full_path_with_windows_separators_is_named_from_the_checkouts_root
    problems = { "missing_copyright_info" => ["C:\\copy\\sub\\game.rb"] }
    found = ReuseLint::Report.new(root: "C:/copy", separator: "\\",
      report: { "non_compliant" => problems, "files" => [], "summary" => {} })

    assert_equal ["sub/game.rb"], found.missing
    assert_equal ["missing_copyright_info: sub/game.rb"], found.problems
  end

  def test_a_backslash_in_a_name_stays_where_the_tool_writes_slashes
    assert_equal "sub/a\\b.rb", ReuseLint.slashed("sub/a\\b.rb", nil)
  end
end
