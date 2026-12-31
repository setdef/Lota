# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # SPDX-SnippetBegin
  # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
  # SPDX-License-Identifier: Zlib

  #--
  module Info
    def version
      [_version_major, _version_minor, _version_revision, _version_codename]
    end

    def version_compatible?(major, minor = (alone = true) && nil, revision = 0)
      version = if major.is_a?(String)
        ArgumentCount.none_after(1, alone)
        written(major)
      else
        [major, minor, revision || 0].map { |number| Lua.check_integer(number) }.join(".")
      end
      _version_compat.any? { |compatible| written(compatible) == version }
    end

    def deprecation_output=(enable)
      raise TypeError, "wrong argument type #{enable.class} (expected true or false)" unless [true, false].include?(enable)

      Deprecation.output = enable
    end

    def deprecation_output?
      Deprecation.output?
    end

    def _version
      Native::VERSION
    end

    def _version_major
      Native::VERSION_MAJOR
    end

    def _version_minor
      Native::VERSION_MINOR
    end

    def _version_revision
      Native::VERSION_REVISION
    end

    def _version_codename
      Native::VERSION_CODENAME
    end

    def _version_compat
      Native::VERSION_COMPATIBILITY
    end

    def _os
      Native::System.os
    end

    # +version+ with <tt>".0"</tt> appended when it has fewer than two dots
    # (love.cpp:317-319 and 339-341).
    private def written(version)
      (version.count(".") < 2) ? "#{version}.0" : version
    end
  end
  # SPDX-SnippetEnd

  extend Info
end
