# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/mac_desktop"
require_relative "../../tasks/windows_desktop"

# WindowsDesktop and MacDesktop name each system's tests that need the
# desktop to themselves, and give Minitest the patterns that run only them or leave
# them out.
class WindowsDesktopTest < Minitest::Test
  def pattern(option) = Regexp.new(option[%r{\A/(.*)/\z}, 1])

  def test_the_desktop_set_runs_the_tests_it_names_and_nothing_else
    only = pattern(WindowsDesktop.only)

    assert_match only, "MouseTest#test_set_position"
    assert_match only, "MouseTest#test_set_grabbed"
    assert_match only, "WindowTest#test_is_occluded"
    assert_match only, "LotaRunTest#test_lovetest_passes_when_run_by_lota_run"
    assert_match only, "WindowStateTest#test_it_describes_sdls_window_as_macos_sees_it"
    refute_match only, "MouseTest#test_is_down"
    refute_match only, "WindowTest#test_set_position"
    window_state = %w[
      test_is_maximized
      test_maximize
      test_is_minimized
      test_minimize
      test_restore
      test_get_fullscreen
      test_set_fullscreen
    ]
    window_state.each { |name| refute_match only, "WindowTest##{name}" }
    refute_match only, "OtherMouseTest#test_set_position"
    refute_match only, "MouseTest#test_set_position_twice"
  end

  def test_the_shared_set_leaves_out_the_desktop_set_and_what_else_it_is_told
    alone = pattern(WindowsDesktop.leave_out)
    with_quick = pattern(WindowsDesktop.leave_out("/\\A(?:LotaRunTest#.*)\\z/"))

    assert_match alone, "MouseTest#test_set_position"
    refute_match alone, "MouseTest#test_is_down"
    refute_match alone, "LotaRunTest#test_a_game_runs_from_the_current_directory"
    assert_match with_quick, "MouseTest#test_set_position"
    assert_match with_quick, "LotaRunTest#test_a_game_runs_from_the_current_directory"
    refute_match with_quick, "MouseTest#test_is_down"
  end

  def test_the_desktop_set_runs_only_the_files_that_hold_its_tests
    assert_equal WindowsDesktop::GROUPS.map(&:file).uniq.sort, WindowsDesktop.files
    assert_includes WindowsDesktop.files, "test/lovetest/mouse_test.rb"
    refute_includes WindowsDesktop.files, "test/lovetest/keyboard_test.rb"
  end

  def test_a_mac_leaves_out_what_takes_the_pointer_the_focus_or_the_screen_and_nothing_else
    left_out = pattern(MacDesktop.leave_out)

    assert_match left_out, "MouseTest#test_set_relative_mode"
    assert_match left_out, "WindowTest#test_set_fullscreen"
    refute_match left_out, "MouseTest#test_is_down"
    refute_match left_out, "WindowTest#test_minimize"
    refute_match left_out, "LotaRunTest#test_a_game_runs_from_the_current_directory"
  end

  # A name that Minitest doesn't give the test leaves nothing out, and says
  # nothing of it. Lövetest's classes are in files of their own.
  def test_each_test_is_named_as_minitest_names_it
    groups = [*WindowsDesktop::GROUPS, *MacDesktop::GROUPS].reject { |group| group.file.start_with?("test/lovetest/") }
    groups.each do |group|
      source = File.read(File.expand_path("../../#{group.file}", __dir__))
      namespace = source.match?(/^module Lota$/) ? "Lota::" : ""
      classes = source.scan(/^ *class (\w+) </).flatten.map { |name| "#{namespace}#{name}" }

      assert_empty group.tests.map { |name| name.split("#").first } - classes, group.file
    end
  end

  def test_each_group_says_why_its_tests_need_the_desktop
    [*WindowsDesktop::GROUPS, *MacDesktop::GROUPS].each do |group|
      refute_empty group.tests, group.file
      refute_empty group.reason, group.file
      group.tests.each { |name| assert_match(/\A(?:Lota::)?[A-Z]\w*#test_\w+\z/, name) }
    end
  end
end
