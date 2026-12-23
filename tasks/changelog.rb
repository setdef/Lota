# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# CHANGELOG.md, in Keep a Changelog's format, read as Cutter reads it to
# pick a release's version (doc/contributors/releasing.md): the entries of
# [Unreleased], and which of them break something. Until the last release
# has its dated section, [Unreleased] still lists what that release
# carried (Changelog.added).
#
# This class reads the text alone; Release reads it from the commits and
# tags it names.
class Changelog
  # An entry: a list item, with any lines that continue it, under the
  # ### heading it is listed under, or nil above any.
  class Entry < Data.define(:heading, :text); end

  # The heading of the changes no release holds yet.
  UNRELEASED = "## [Unreleased]"

  # A released section's heading: ## [0.3.1] - 2026-11-09.
  DATED = /\A## \[(?<version>[^\]]+)\] - (?<date>\d{4}-\d{2}-\d{2})\s*\z/

  # A list item that starts an entry, as against a line that continues one.
  ITEM = /\A[-*]\s/

  # An entry that says it breaks something: one that starts with the marker
  # as Cutter reads it, bold, with the colon inside. Any other spelling
  # would release the break as a version that says nothing broke.
  BREAKING = /\A[-*]\s+\*\*Breaking:\*\*/

  # The heading whose every entry is a breaking change, marked or not.
  REMOVED = "### Removed"

  # Raised when the text is not a changelog this class can read.
  class Malformed < StandardError; end

  # The entries of +entries+ that +previous+ does not hold, in order. An
  # entry listed twice in +entries+ and once in +previous+ is added once.
  def self.added(entries, previous)
    left = previous.tally
    entries.reject do |entry|
      next false unless left[entry].to_i.positive?

      left[entry] -= 1
      true
    end
  end

  # Whether any of +entries+ is a breaking change.
  def self.breaking?(entries)
    entries.any? { |entry| entry.heading == REMOVED || entry.text.match?(BREAKING) }
  end

  # [text] The changelog's Markdown.
  def initialize(text)
    @lines = text.lines.map { |line| line.end_with?("\n") ? line : "#{line}\n" }
  end

  # The entries of [Unreleased].
  def unreleased
    parse(section(unreleased_heading))
  end

  # Whether +version+ has its dated section.
  def released?(version)
    @lines.any? { |line| line.match(DATED)&.[](:version) == version }
  end

  # The highest version that has its dated section, or nil when none has.
  def latest_release
    @lines.filter_map { |line| line.match(DATED)&.[](:version) }.max_by { |version| Gem::Version.new(version) }
  end

  private def unreleased_heading
    @lines.index { |line| line.chomp == UNRELEASED } or raise Malformed, "the changelog has no #{UNRELEASED} section"
  end

  # The lines after +heading+, up to the next section's heading.
  private def section(heading)
    @lines.drop(heading + 1).take_while { |line| !line.start_with?("## ") }
  end

  # The entries of +lines+, each with the indented lines that continue it.
  private def parse(lines)
    heading = nil
    lines.each_with_object([]) do |line, entries|
      if line.start_with?("### ")
        heading = line.strip
      elsif line.match?(ITEM)
        entries << Entry.new(heading, line.rstrip)
      elsif entries.any? && line.match?(/\A\s+\S/)
        entries[-1] = entries.last.with(text: "#{entries.last.text}\n#{line.rstrip}")
      end
    end
  end
end
