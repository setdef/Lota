# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The tests that need the desktop to themselves on one system, by name and
# with each one's reason: WindowsDesktop (tasks/windows_desktop.rb) and
# MacDesktop (tasks/mac_desktop.rb), which list them in GROUPS and extend
# this. What runs beside a person or another program leaves them out.
module DesktopTests
  # Tests of one file that need the desktop for one reason: +file+ runs
  # +tests+, each "Class#test", and +reason+ says why.
  class Group < Data.define(:file, :tests, :reason)
  end

  # Every test of the set.
  def names = self::GROUPS.flat_map(&:tests)

  # The files that hold the set.
  def files = self::GROUPS.map(&:file).uniq.sort

  # Minitest's --include pattern for the set.
  def only = "/#{alternatives}/"

  # Minitest's --exclude pattern for the set and, when given, +also+,
  # another --exclude pattern, such as QUICK_EXCLUDE.
  def leave_out(also = nil)
    inner = [alternatives, *(also && also[%r{\A/(.*)/\z}, 1])]
    "/#{inner.map { |pattern| "(?:#{pattern})" }.join('|')}/"
  end

  private def alternatives = "\\A(?:#{names.map { |name| Regexp.escape(name) }.join('|')})\\z"
end
