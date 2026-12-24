# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/changelog"

# Changelog reads [Unreleased] as entries, and tells what a commit adds
# since the release before it and whether any of that is breaking.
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

  def test_a_version_is_released_once_it_has_its_dated_section
    log = Changelog.new(TEXT)

    assert log.released?("0.3.1")
    refute log.released?("0.4.0")
    refute log.released?("Unreleased")
  end

  def test_the_latest_release_is_the_highest_version_with_a_dated_section
    text = "## [Unreleased]\n\n## [0.10.0] - 2026-11-12\n\n## [0.9.0] - 2026-11-11\n"

    assert_equal "0.10.0", Changelog.new(text).latest_release
    assert_nil Changelog.new("## [Unreleased]\n").latest_release
  end

  def test_a_changelog_without_unreleased_is_malformed
    assert_raises(Changelog::Malformed) { Changelog.new("# Changelog\n").unreleased }
  end

  def test_added_is_what_the_previous_release_did_not_list_counting_repeats
    old = entry(ADDED, "- Old.")
    new = entry(ADDED, "- New.")
    same_text_elsewhere = entry(CHANGED, "- Old.")

    assert_equal [new, same_text_elsewhere], Changelog.added([old, new, same_text_elsewhere], [old])
    assert_equal [old], Changelog.added([old, old], [old])
    assert_empty Changelog.added([old], [old, old])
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
    assert_equal "0.3.1", Changelog.new(TEXT.chomp).latest_release
  end
end
