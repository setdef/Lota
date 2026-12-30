# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# CHANGELOG.md, in Keep a Changelog's format, read as Cutter reads it to
# pick a release's version (doc/contributors/releasing.md): the entries that
# came since a release, and which of them break something. The section of the
# version that a run is testing has its date before the version has its tag, so
# those entries may stand under a dated heading as well as under [Unreleased].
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

  # Those of +entries+ that are breaking changes.
  def self.breaking(entries)
    entries.select { |entry| entry.heading == REMOVED || entry.text.match?(BREAKING) }
  end

  # [text] The changelog's Markdown.
  def initialize(text)
    @lines = text.lines.map { |line| line.end_with?("\n") ? line : "#{line}\n" }
  end

  # The entries of [Unreleased].
  def unreleased
    parse(section(unreleased_heading))
  end

  # The versions that have a dated section, the highest first.
  def dated
    @lines.filter_map { |line| line.match(DATED)&.[](:version) }.sort_by { |version| Gem::Version.new(version) }.reverse
  end

  # The entries of [Unreleased], and of the dated section of each version
  # higher than +version+.
  def since(version)
    newer = dated.take_while { |other| Gem::Version.new(other) > Gem::Version.new(version) }
    unreleased + newer.flat_map { |other| parse(section(dated_heading(other))) }
  end

  private def unreleased_heading
    @lines.index { |line| line.chomp == UNRELEASED } or raise Malformed, "the changelog has no #{UNRELEASED} section"
  end

  private def dated_heading(version)
    @lines.index { |line| line.match(DATED)&.[](:version) == version }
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
