# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/outside_bundle"

# A stand-in for Bundler answers here, since a system's tests run either
# under Bundler or without it.
class OutsideBundleTest < Minitest::Test
  # A Bundler whose environment without its bundle is a mark on the block's
  # answer.
  MARKING = Object.new.tap { |bundler| def bundler.with_unbundled_env = "unbundled #{yield}" }

  def test_bundler_is_found_where_it_is_loaded
    loaded = Module.new { const_set(:Bundler, MARKING) }

    assert_same MARKING, OutsideBundle.bundler(loaded)
    assert_nil OutsideBundle.bundler(Module.new)
  end

  def test_under_bundler_the_block_runs_in_the_environment_without_its_bundle
    assert_equal "unbundled built", OutsideBundle.new(bundler: MARKING).run { "built" }
  end

  def test_without_bundler_the_block_runs_as_it_is
    assert_equal "built", OutsideBundle.new(bundler: nil).run { "built" }
  end

  def test_this_process_runs_the_block_outside_any_bundle
    assert_nil OutsideBundle.new.run { ENV.fetch("BUNDLE_GEMFILE", nil) }
  end
end
