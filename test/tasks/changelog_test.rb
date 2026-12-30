# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/changelog"

# Changelog reads sections as entries, and tells what came since a release
# and whether any of that is breaking.
class ChangelogTest < Minitest::Test
  TEXT = <<~MARKDOWN
    # Changelog

    Preamble.

    ## [Unreleased]

    ### Added

    - A new function.
    - A wrapped entry
      that goes on.

    ### Changed

    - **Breaking:** an old function is gone.

    ## [0.3.1] - 2026-11-09

    ### Fixed

    - An old fix.

    ## [0.3.0] - 2026-11-08

    - An older change.
  MARKDOWN

  def entry(heading, text) = Changelog::Entry.new(heading, text)

  ADDED = "### Added"
  CHANGED = "### Changed"

  def test_unreleased_is_its_entries_under_their_headings_with_wrapped_lines_kept
    assert_equal [
      entry(ADDED, "- A new function."),
      entry(ADDED, "- A wrapped entry\n  that goes on."),
      entry(CHANGED, "- **Breaking:** an old function is gone."),
    ], Changelog.new(TEXT).unreleased
  end

  def test_dated_is_each_version_with_a_dated_section_the_highest_first
    text = "## [Unreleased]\n\n## [0.9.0] - 2026-11-11\n\n## [0.10.0] - 2026-11-12\n"

    assert_equal %w[0.10.0 0.9.0], Changelog.new(text).dated
    assert_empty Changelog.new("## [Unreleased]\n").dated
  end

  # Cutter dates a version's section before CI tests it, and tags it after.
  def test_what_came_since_a_release_stands_under_unreleased_and_each_higher_version
    log = Changelog.new(TEXT)

    assert_equal log.unreleased, log.since("0.3.1")
    assert_equal [*log.unreleased, entry("### Fixed", "- An old fix.")], log.since("0.3.0")
    assert_equal [*log.unreleased, entry("### Fixed", "- An old fix."), entry(nil, "- An older change.")], log.since("0.2.0")
  end

  def test_a_changelog_without_unreleased_is_malformed
    assert_raises(Changelog::Malformed) { Changelog.new("# Changelog\n").unreleased }
  end

  # Cutter reads the marker in this one form.
  def test_breaking_is_an_entry_that_starts_with_the_marker
    marked = entry(CHANGED, "- **Breaking:** gone.")

    assert_equal [marked], Changelog.breaking([entry(CHANGED, "- Kept."), marked])
    ["Breaking: gone.", "**Breaking**: gone.", "Gone. **Breaking:** yes.", "Fixes a Breaking: label in a message."].each do |text|
      assert_empty Changelog.breaking([entry(CHANGED, "- #{text}")]), text
    end
  end

  def test_every_removal_is_breaking
    removed = entry("### Removed", "- An old function.")

    assert_equal [removed], Changelog.breaking([removed])
  end

  def test_a_changelog_whose_last_line_has_no_newline_reads_the_same
    assert_equal Changelog.new(TEXT).unreleased, Changelog.new(TEXT.chomp).unreleased
    assert_equal Changelog.new(TEXT).since("0.2.0"), Changelog.new(TEXT.chomp).since("0.2.0")
  end
end
