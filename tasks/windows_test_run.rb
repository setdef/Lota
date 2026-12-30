# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "windows_desktop"
require_relative "windows_excluded"

# What a run of the Windows checks' tests runs, by the flags it is given
# (.github/windows_checks.rb, tests): --quick, and --shared or --desktop.
class WindowsTestRun
  FLAGS = %w[--quick --shared --desktop].freeze

  def initialize(flags)
    unless (flags - FLAGS).empty? && flags.uniq == flags && (flags & %w[--shared --desktop]).size < 2
      raise ArgumentError, "tests takes LOGS and, optionally, --quick, and --shared or --desktop"
    end

    @flags = flags
  end

  # The files it runs of +suite+, those rake test runs: all but those under
  # a path in +excluded+, unless they are among +units+, the unit tests,
  # which a push from Windows runs too.
  def files(suite, units:, excluded:)
    run = suite.sort.select { |file| units.include?(file) || !file.start_with?(*excluded) }
    flag?("--desktop") ? run & WindowsDesktop.files : run
  end

  # Minitest's options for its tests, where +quick+ is the --exclude pattern
  # of the quick gate. Every run leaves out the tests WindowsExcluded names.
  def options(quick)
    left_out = WindowsExcluded.leave_out(flag?("--quick") ? quick : nil)
    return ["--include", WindowsDesktop.only, "--exclude", left_out] if flag?("--desktop")

    ["--exclude", flag?("--shared") ? WindowsDesktop.leave_out(left_out) : left_out]
  end

  # The Rake tasks to run before the tests and once they have passed: a run
  # that leaves out no more than a push does records what the tests cover,
  # and checks it against the push's floors.
  def before = whole? ? %w[coverage:record] : []
  def after = whole? ? %w[coverage:check] : []

  private def whole? = !flag?("--quick") && !flag?("--desktop")

  private def flag?(name) = @flags.include?(name)
end
