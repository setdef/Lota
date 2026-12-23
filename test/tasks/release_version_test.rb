# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/release_version"

# Which version a run builds everything as, and which it refuses to.
class ReleaseVersionTest < Minitest::Test
  def built(named, rehearsal: false, rubies: ["4.1.0"]) = ReleaseVersion.built(named, rehearsal:, rubies:)

  def test_a_run_builds_as_the_version_cutter_names
    assert_equal "0.9.0", built("0.9.0")
    assert_equal "0.9.0", built("0.9.0", rehearsal: true)
  end

  def test_a_run_that_would_release_nothing_leaves_the_version_alone
    assert_equal "", built("")
  end

  # A rehearsal builds every file a release would, so it needs a version of
  # a release's form, and one that no release has.
  def test_a_rehearsal_builds_as_a_version_no_release_has
    assert_equal "0.0.1", built("", rehearsal: true)
  end

  # 1.0.0 freezes Lota's API and ships only on a released Ruby
  # (doc/contributors/releasing.md), so no 1.0 or later goes out while the
  # Ruby the commit pins is a preview or a release candidate; a version below
  # 1.0 still does.
  def test_one_point_oh_is_refused_while_the_pinned_ruby_is_a_preview
    error = assert_raises(Release::Refusal) { built("1.0.0", rubies: ["4.1.0-preview1"]) }

    assert_match(%r{pins Ruby 4\.1\.0-preview1, which is not a release.*\(doc/contributors/releasing\.md\)}, error.message)
    assert_raises(Release::Refusal) { built("1.0.0", rubies: ["4.1.0-rc1"]) }
    assert_raises(Release::Refusal) { built("2.0.0", rubies: ["4.1.0-rc1"]) }
    assert_equal "0.4.0", built("0.4.0", rubies: ["4.1.0-preview1"])
  end

  def test_one_point_oh_is_built_on_a_released_ruby
    assert_equal "1.0.0", built("1.0.0")
  end

  # The guard fails closed: what it cannot read is no released Ruby.
  def test_one_point_oh_is_refused_when_the_commit_pins_no_ruby
    error = assert_raises(Release::Refusal) { built("1.0.0", rubies: []) }

    assert_match(/mise\.lock names no version of Ruby/, error.message)
    assert_equal "0.4.0", built("0.4.0", rubies: [])
  end

  def test_one_point_oh_is_refused_when_the_commit_pins_more_than_one_ruby
    error = assert_raises(Release::Refusal) { built("1.0.0", rubies: ["4.1.0", "4.1.1"]) }

    assert_match(/mise\.lock names more than one version of Ruby: 4\.1\.0 and 4\.1\.1/, error.message)
    assert_equal "0.4.0", built("0.4.0", rubies: ["4.1.0", "4.1.1"])
  end

  def test_what_is_not_a_version_of_a_release_is_refused
    ["1.0.0-rc.1", "v0.4.0", "0.4"].each do |named|
      assert_raises(Release::Refusal, named) { built(named) }
    end
  end
end
