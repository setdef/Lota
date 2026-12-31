# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/locked_gems"

# LockedGems finds the gems a tool runs on among all that Gemfile.lock pins.
class LockedGemsTest < Minitest::Test
  LOCK = <<~LOCK
    GEM
      remote: https://rubygems.org/
      specs:
        linter (1.2.0)
          linter-ast (>= 1.0)
        linter-ast (1.0.1)
          syntax (~> 3.0)
        rake (13.4.2)
        syntax (3.1.0)
          linter-ast

    PLATFORMS
      ruby

    DEPENDENCIES
      linter
      rake
  LOCK

  def test_a_tools_gems_are_its_own_and_every_one_they_depend_on
    assert_equal %w[linter-1.2.0 linter-ast-1.0.1 syntax-3.1.0], LockedGems.closure(LOCK, /\Alinter\z/)
    assert_empty LockedGems.closure(LOCK, /\Aabsent\z/)
  end

  # Bundler switches to the version a lockfile lists, so another than Ruby's
  # is one that bin/setup and each CI job download.
  def test_each_lockfile_asks_for_the_bundler_that_comes_with_ruby
    root = File.expand_path("../..", __dir__)
    rubys = Dir.glob("bundler-*.gemspec", base: Gem.default_specifications_dir)

    ["Gemfile.lock", *Dir.glob("test/games/*/Gemfile.lock", base: root)].each do |lockfile|
      locked = Bundler::LockfileParser.new(File.read(File.join(root, lockfile))).bundler_version

      assert_equal rubys, ["bundler-#{locked}.gemspec"], lockfile
    end
  end
end
