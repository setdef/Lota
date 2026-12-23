# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "release"

# Whether CHANGELOG.md marks what a commit breaks of Lota's API
# (doc/contributors/releasing.md). A release's version comes from the
# changelog, so a break that no entry marks would go out as a version that
# says nothing broke.
module ApiCheck
  # Returns what the check found, or raises Release::Refusal. +previous+ is
  # the version of the newest release tag before the commit, or nil;
  # +entries+, the CHANGELOG.md entries the commit adds since
  # (Release#added); +breaks+, what ApiDiff found that sig/ removes or
  # changes since. Refuses a break when no entry marks one, and a clone with
  # no release tag, which leaves nothing to compare with.
  def self.verdict(previous:, entries:, breaks:)
    raise Release::Refusal, "no release tag comes before this commit; fetch the tags" unless previous
    return "sig/ removes and changes nothing of Lota's API since v#{previous}" if breaks.empty?
    raise Release::Refusal, unmarked(previous, breaks) unless Changelog.breaking?(entries)

    "sig/ breaks Lota's API since v#{previous}, and CHANGELOG.md's [Unreleased] has a breaking entry"
  end

  # What to say of +breaks+ that no entry marks.
  def self.unmarked(previous, breaks)
    "sig/ removes or changes Lota's API since v#{previous}, and CHANGELOG.md's [Unreleased] has no **Breaking:** entry. " \
      "Add one for each, or restore the API:\n#{breaks.map { |line| "  #{line}\n" }.join}"
  end
end
