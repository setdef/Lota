# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/version"

# The files of a release state its version (doc/contributors/releasing.md),
# and those of a later commit the last release's.
class VersionTest < Minitest::Test
  def test_version_is_a_releases
    assert_match(/\A\d+\.\d+\.\d+\z/, Lota::VERSION)
  end
end
