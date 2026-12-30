# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/release_ruby"

# Which Ruby each version of Lota may ship on.
class ReleaseRubyTest < Minitest::Test
  def refused(version, *rubies)
    assert_raises(Release::Refusal) { ReleaseRuby.check(version, rubies) }.message
  end

  # 1.0.0 freezes Lota's API and ships only on a released Ruby
  # (doc/contributors/releasing.md), so no 1.0 or later goes out while the
  # Ruby the commit pins is a preview or a release candidate; a version below
  # 1.0 still does.
  def test_one_point_oh_is_refused_while_the_pinned_ruby_is_a_preview
    assert_match(%r{pins Ruby 4\.1\.0-preview1, which is not a release.*\(doc/contributors/releasing\.md\)},
      refused("1.0.0", "4.1.0-preview1"))
    refused("1.0.0", "4.1.0-rc1")
    refused("2.0.0", "4.1.0-rc1")
  end

  # The guard fails closed: what it cannot read is no released Ruby.
  def test_one_point_oh_is_refused_when_the_commit_pins_no_ruby
    assert_match(/mise\.lock names no version of Ruby/, refused("1.0.0"))
  end

  def test_one_point_oh_is_refused_when_the_commit_pins_more_than_one_ruby
    assert_match(/mise\.lock names more than one version of Ruby: 4\.1\.0 and 4\.1\.1/, refused("1.0.0", "4.1.0", "4.1.1"))
  end

  def test_a_released_ruby_may_ship_in_any_version_and_any_ruby_below_one_point_oh
    [["1.0.0", "4.1.0"], ["0.9.0", "4.1.0"], ["0.9.0", "4.1.0-preview1"], ["0.9.0"], ["0.9.0", "4.1.0", "4.1.1"]].each do |version, *rubies|
      assert_nil ReleaseRuby.check(version, rubies)
    end
  end
end
