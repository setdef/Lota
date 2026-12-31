# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Writes static archives in ar(5)'s format for the tests that compare them,
# without the ar of the computer the test runs on: Apple's ar drops a member
# that isn't an object file.
module ArchiveImage
  MAGIC = "!<arch>\n".b.freeze

  # Writes +bytes+ to +name+ under +root+ and returns its path.
  def write_archive(root, name, bytes)
    File.join(root, name).tap { |path| File.binwrite(path, bytes) }
  end

  # BSD's form: each name of over 16 bytes first in its member's data,
  # padded with NULs to a multiple of 8, as Apple's ar pads it.
  def archive(*members, date: 0)
    MAGIC + members.map do |name, body|
      next entry(name, body, date) if name.bytesize <= 16

      padded = name.ljust((name.bytesize + 8) & ~7, "\0")
      entry("#1/#{padded.bytesize}", padded + body, date)
    end.join
  end

  # GNU's form: each name ends in a slash, and each long one is in the "//"
  # table, by its offset there.
  def gnu_archive(*members)
    table = +""
    entries = members.map do |name, body|
      next entry(name, body) if name == "/"
      next entry("#{name}/", body) if name.bytesize < 16

      offset = table.bytesize
      table << "#{name}/\n"
      entry("/#{offset}", body)
    end
    MAGIC + entry("//", table) + entries.join
  end

  private def entry(name, body, date = 0)
    body = body.b
    header = format("%-16s%-12d%-6d%-6d%-8s%-10d`\n", name, date, date, date, "100644", body.bytesize)
    header.b + body + ((body.bytesize.odd? ? "\n" : "").b)
  end
end
