# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"

# What a Gemfile.lock pins, for a check that depends on some gems alone.
module LockedGems
  # The gems +lock+, a Gemfile.lock's text, pins whose names match
  # +pattern+, and every gem they depend on, each as its name, version, and
  # platform, sorted.
  def self.closure(lock, pattern)
    specs = Bundler::LockfileParser.new(lock).specs.group_by(&:name)
    found = {}
    waiting = specs.keys.grep(pattern)
    while (name = waiting.pop)
      next if found.key?(name) || !specs.key?(name)

      found[name] = specs.fetch(name)
      waiting.concat(found.fetch(name).flat_map(&:dependencies).map(&:name))
    end
    found.values.flatten.map(&:full_name).sort
  end
end
