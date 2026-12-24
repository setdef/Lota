# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "yaml"

# How many lines and branches of each file the tests may miss on one
# system. A file that isn't listed may miss none. The numbers only go down,
# until the list is empty.
#
# They count misses, not a percentage: a percentage falls when someone
# deletes tested code, and hides a new untested line in a file of a
# thousand tested ones.
class CoverageFloors
  KINDS = %w[lines branches].freeze

  HEADER = <<~TEXT
    # SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
    # SPDX-License-Identifier: AGPL-3.0-or-later
    #
    # The lines and branches of each file that no test runs on this system.
    # A file that isn't here has none. rake coverage:raise writes this file
    # (doc/contributors/development.md, "What no test runs").
  TEXT

  def self.read(path) = parse(File.read(path))

  # Writes the file at +path+, with the same bytes on every system: text
  # mode on Windows would end each line with CRLF.
  def write(path) = File.binwrite(path, to_s)

  # The floors that +text+, a file of them, has.
  def self.parse(text) = new(YAML.safe_load(text))

  # [allowed] By path, how many of each of KINDS the tests may miss.
  def initialize(allowed)
    @allowed = allowed
  end

  # What +missed+ has beyond these floors, each a line for a person to
  # read. +missed+ has, by path, the places missed of each of KINDS.
  def problems(missed)
    missed.sort.flat_map do |path, places|
      KINDS.filter_map do |kind|
        found = places.fetch(kind)
        most = allowed(path, kind)
        "#{path} misses #{kind} #{found.join(', ')} (#{most} allowed)" if found.size > most
      end
    end
  end

  # These floors with each number lowered to what +missed+ has, where that
  # is fewer, and without the files that miss nothing or are gone.
  def raised(missed)
    lowest = @allowed.slice(*missed.keys).to_h do |path, _|
      [path, KINDS.to_h { |kind| [kind, [allowed(path, kind), missed.dig(path, kind).size].min] }]
    end
    self.class.new(lowest.reject { |_, counts| counts.values.sum.zero? })
  end

  # What these floors allow beyond +before+, the same system's earlier ones,
  # each a line for a person to read. A file that +renamed+ has, by its new
  # path, keeps the floor of its old one.
  def lifted(before, renamed: {})
    @allowed.keys.product(KINDS).filter_map do |path, kind|
      most = before.allowed(renamed.fetch(path, path), kind)
      "#{path}: from #{most} to #{allowed(path, kind)} #{kind}" if allowed(path, kind) > most
    end
  end

  def ==(other) = other.is_a?(self.class) && to_s == other.to_s

  # The file's text.
  def to_s = HEADER + YAML.dump(@allowed.sort.to_h).delete_prefix("---\n")

  # How many of +kind+ the tests may miss of the file at +path+.
  def allowed(path, kind) = @allowed.dig(path, kind) || 0
end
