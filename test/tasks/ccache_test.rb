# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/ccache"

# Ccache gives CMake's builds the compiler launcher to use.
class CcacheTest < Minitest::Test
  def environment(env = {}, ccache: "/bin/ccache", platform: "linux")
    Ccache.environment(env, ccache:, root: "/lota", platform:)
  end

  def test_each_language_of_the_system_compiles_through_ccache_from_any_checkout
    assert_equal({
      "CMAKE_C_COMPILER_LAUNCHER" => "/bin/ccache",
      "CMAKE_CXX_COMPILER_LAUNCHER" => "/bin/ccache",
      "CCACHE_BASEDIR" => "/lota",
    }, environment)
    assert_equal "/bin/ccache", environment(platform: "macos").fetch("CMAKE_OBJCXX_COMPILER_LAUNCHER")
  end

  def test_what_the_environment_sets_stays_an_empty_launcher_too
    given = environment({ "CMAKE_C_COMPILER_LAUNCHER" => "", "CCACHE_BASEDIR" => "/work" })

    assert_equal %w[CMAKE_CXX_COMPILER_LAUNCHER], given.keys
  end

  def test_without_ccache_nothing_changes
    assert_empty environment(ccache: nil)
  end
end
