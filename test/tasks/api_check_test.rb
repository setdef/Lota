# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/api_check"
require_relative "../../tasks/api_diff"

# Whether a commit whose sig/ breaks Lota's API passes, by what its
# CHANGELOG.md and the commits since the last release say.
class ApiCheckTest < Minitest::Test
  ADDED = [Changelog::Entry.new("### Added", "- A new function.")].freeze
  BREAKING = [Changelog::Entry.new("### Changed", "- **Breaking:** an old function is gone.")].freeze

  PAUSE = ApiDiff::Break.new("removed", "Lota::Audio.pause", "() -> void")

  def verdict(breaks:, entries: [], previous: "0.3.1", waivers: []) = ApiCheck.verdict(previous:, entries:, breaks:, waivers:)

  def broken(name, how: "changed") = ApiDiff::Break.new(how, name, "() -> void")

  def breaking(text) = Changelog::Entry.new("### Changed", "- **Breaking:** #{text}")

  # The breaks among those named +names+ that the check refuses over the
  # +entries+ and +waivers+, by name.
  def refused(*names, entries: [], waivers: [])
    verdict(breaks: names.map { |name| name.is_a?(String) ? broken(name) : name }, entries:, waivers:)
    []
  rescue Release::Refusal => e
    e.message.scan(/^  (?:removed|changed) (.+): /).flatten
  end

  def test_a_break_fails_the_check_until_an_entry_marks_it
    [[], ADDED, BREAKING].each do |entries|
      error = assert_raises(Release::Refusal) { verdict(breaks: [PAUSE], entries:) }

      assert_includes error.message, PAUSE.to_s
      assert_includes error.message, "**Breaking:**"
    end
    assert_includes verdict(breaks: [PAUSE], entries: ADDED + [breaking("`Lota::Audio.pause` is gone.")]), "each marked"
  end

  # The changelog often lists other breaking changes already.
  def test_only_the_breaks_that_no_breaking_entry_has_are_refused
    entries = [breaking("`Lota::Audio.stop` and `pause` raise."), Changelog::Entry.new("### Added", "- `Lota::Audio.play`.")]

    assert_equal %w[Lota::Audio.play Lota::Video.pause],
      refused("Lota::Audio.stop", "Lota::Audio.pause", "Lota::Audio.play", "Lota::Video.pause", entries:)
  end

  def test_an_entry_has_a_name_only_as_a_whole_and_in_code
    assert_equal %w[Lota::Font#size], refused("Lota::Font#size", entries: [breaking("`Lota::Font#size=` and `Lota::Font#size?` raise.")])
    assert_equal %w[Lota::Font#size], refused("Lota::Font#size", entries: [breaking("The size of a `Lota::Font` is a Float.")])
    assert_equal %w[Lota::Font#size=], refused("Lota::Font#size=", entries: [breaking("`Lota::Font#size` is a Float.")])
    assert_empty refused("Lota::Font#size=", entries: [breaking("`Lota::Font#size = nil` raises.")])
  end

  # An example in an entry can name a variable after a method.
  def test_a_variable_in_an_entrys_code_is_no_name
    assert_equal %w[Lota::Graphics.canvas],
      refused("Lota::Graphics.canvas", entries: [breaking("`Lota::Graphics.readback_texture(canvas, 1)` and `canvas.render_to(1)` raise.")])
  end

  def test_an_entry_for_a_class_that_is_gone_covers_what_was_in_it
    gone = [broken("Lota::Mesh", how: "removed"), broken("Lota::Mesh#draw", how: "removed"), broken("Lota::Mesh includes Lota::Object")]

    assert_empty refused(*gone, entries: [breaking("`Lota::Mesh` is gone.")])
    assert_equal %w[Lota::Meshes.new], refused(*gone, "Lota::Meshes.new", entries: [breaking("`Lota::Mesh` is gone.")])
  end

  def test_a_commit_can_say_that_a_change_breaks_nothing
    names = %w[Lota::Native::Mesh#draw Lota::Fuser.main Lota::Audio.stop]

    assert_equal %w[Lota::Audio.stop], refused(*names, waivers: ["Lota::Native::Mesh#draw, Lota::Fuser.main (only Lota calls them)"])
  end

  def test_a_waiver_needs_a_reason
    error = assert_raises(Release::Refusal) { verdict(breaks: [PAUSE], waivers: ["Lota::Audio.pause"]) }

    assert_includes error.message, "malformed trailer, Not-breaking: Lota::Audio.pause;"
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
