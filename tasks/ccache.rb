# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# How CMake's builds compile through ccache, wherever it is on PATH: a new
# checkout then builds from what another on this computer compiled. Every
# rake sets it alike, since a build configured with it and then without it
# compiles everything again (ToolStamp).
module Ccache
  # The languages CMake compiles on each system. CMake warns of a launcher
  # for a language the project never enables.
  LANGUAGES = { "macos" => %w[C CXX OBJC OBJCXX] }.tap { |languages| languages.default = %w[C CXX] }.freeze

  # What the environment gains from +env+, in the checkout at +root+ on
  # +platform+, given the path of +ccache+, or nil where there is none: a
  # compiler launcher for each language, and the folder below which ccache
  # takes paths as relative, so that where a checkout is changes nothing.
  # What +env+ sets already stays, an empty launcher too.
  def self.environment(env, ccache:, root:, platform:)
    return {} unless ccache

    LANGUAGES[platform].to_h { |language| ["CMAKE_#{language}_COMPILER_LAUNCHER", ccache] }
      .merge("CCACHE_BASEDIR" => root).except(*env.keys)
  end
end
