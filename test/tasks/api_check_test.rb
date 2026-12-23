# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/api_check"

# Whether a commit whose sig/ breaks Lota's API passes, by what its
# CHANGELOG.md says.
class ApiCheckTest < Minitest::Test
  ADDED = [Changelog::Entry.new("### Added", "- A new function.")].freeze
  BREAKING = [Changelog::Entry.new("### Changed", "- **Breaking:** an old function is gone.")].freeze

  def verdict(breaks:, entries: [], previous: "0.3.1") = ApiCheck.verdict(previous:, entries:, breaks:)

  def test_an_api_break_fails_the_check_until_an_entry_marks_it
    breaks = ["removed Lota::Graphics.circle: () -> void"]
    [[], ADDED].each do |entries|
      error = assert_raises(Release::Refusal) { verdict(breaks:, entries:) }

      assert_includes error.message, breaks.first
      assert_includes error.message, "**Breaking:**"
    end
    assert_includes verdict(breaks:, entries: ADDED + BREAKING), "has a breaking entry"
  end

  def test_an_api_that_kept_everything_passes_the_check
    assert_includes verdict(breaks: []), "since v0.3.1"
  end

  # Without the tags, there is nothing to compare with, and a pass would
  # say that nothing broke.
  def test_the_api_check_fails_with_no_release_tag_fetched
    assert_match(/fetch the tags/, assert_raises(Release::Refusal) { verdict(previous: nil, breaks: []) }.message)
  end
end
