# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/windows_excluded"

# What the Windows checks leave out, a file or a test at a time, each by
# name and with its reason.
class WindowsExcludedTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def read(file) = File.read(File.join(ROOT, file))

  def test_each_file_left_out_is_one_file_of_tests_with_a_reason
    WindowsExcluded::FILES.each do |file, reason|
      assert_match(/_test\.rb\z/, file)
      assert_path_exists File.join(ROOT, file)
      refute_empty reason, file
    end
  end

  def test_each_test_left_out_is_in_the_file_it_is_listed_under
    WindowsExcluded::GROUPS.each do |group|
      refute_empty group.reason, group.file
      refute_includes WindowsExcluded::FILES.keys, group.file
      source = read(group.file)
      group.tests.each do |name|
        class_name, method = name.split("#")
        assert_match(/^ *class #{class_name} </, source, name)
        assert_match(/^ *def #{method}\b/, source, name)
      end
    end
  end

  def test_the_binding_generators_tests_are_not_left_out
    left_out = WindowsExcluded::FILES.keys + WindowsExcluded.files

    assert_empty(left_out.grep(%r{\Atest/tasks/bindings/}))
  end

  def test_a_push_from_windows_leaves_out_the_desktops_tests_too
    pattern = Regexp.new(WindowsExcluded.at_once[1...-1])

    assert_match pattern, WindowsExcluded.names.first
    assert_match pattern, WindowsDesktop.names.first
  end

  def test_the_report_names_what_is_left_out_with_why
    report = WindowsExcluded.report
    file, reason = WindowsExcluded::FILES.first
    group = WindowsExcluded::GROUPS.first

    assert_includes report, "Not run: #{file}, #{reason}"
    assert_includes report, "Not run: #{group.tests.join(', ')}, #{group.reason}"
    assert_equal WindowsExcluded::FILES.size + WindowsExcluded::GROUPS.size, report.size
  end

  def test_the_pattern_leaves_out_each_test_by_its_whole_name
    pattern = Regexp.new(WindowsExcluded.leave_out[1...-1])

    assert_match pattern, WindowsExcluded.names.first
    refute_match pattern, "#{WindowsExcluded.names.first}_too"
  end
end
