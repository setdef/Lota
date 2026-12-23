# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# How a Ruby file with an SPDX header begins: the frozen_string_literal
# comment, then the header between #-- and #++, which keeps RDoc from
# publishing it. rake reuse:normalize_ruby writes files that way.
module RubyHeader
  # The Ruby files of a repository that are written this way, by their
  # paths from its root.
  FILES = "**/*.{rb,rake,gemspec}"

  # Those left as they are: other people's code, scratch, and hidden ones.
  LEFT = %r{\A(?:vendor/|test/fixtures/|tmp/|\.)}

  # Whether the file at +path+, from the repository's root, is one of them.
  def self.covers?(path)
    File.fnmatch?(FILES, path, File::FNM_PATHNAME | File::FNM_EXTGLOB) && !path.match?(LEFT)
  end

  # +content+ with its top written that way, or +content+ itself when it has
  # no SPDX header.
  def self.normalize(content)
    spdx = content[/(# SPDX-FileCopyrightText:[^\n]+\n(?:#[^\n]*\n)*# SPDX-License-Identifier:[^\n]+\n)/m, 1]
    return content unless spdx

    rest = content
      .sub(/^# frozen_string_literal: true\n+/, "")
      .sub(/^#--\s*\n/, "")
      .sub(spdx, "")
      .sub(/^#\+\+\s*\n/, "")
      .sub(/\A\n+/, "")
    frozen = "# frozen_string_literal: true\n\n" if content.match?(/^# frozen_string_literal: true/)
    "#{frozen}#--\n#{spdx}#++\n\n#{rest}"
  end
end
