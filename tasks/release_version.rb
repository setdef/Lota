# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "release"

# The version a CI run builds everything as (doc/contributors/releasing.md):
# the one Cutter would release its commit as, once Lota's own rule for 1.0.0
# has passed it.
module ReleaseVersion
  # 1.0.0 freezes Lota's API.
  FROZEN = Gem::Version.new("1.0.0")

  # What a rehearsal builds as: the version Lota::VERSION's 0.0.1.dev comes
  # before, which no release has.
  REHEARSAL = "0.0.1"

  # The version to build as, or "" for the repository's 0.0.1.dev. +named+
  # is the version Cutter names, or "" where it would release nothing;
  # +rehearsal+, whether the run builds a release's files to publish none;
  # +rubies+, the versions of Ruby the commit pins (Release#rubies).
  def self.built(named, rehearsal:, rubies:)
    version = (named.empty? && rehearsal) ? REHEARSAL : named
    check_ruby(version, rubies) unless version.empty?
    version
  end

  # Refuses +version+ 1.0.0 or later unless +rubies+ are one released
  # version, since it ships only on the Ruby it will live on. A commit whose
  # pin names none, or more than one, is refused too, since no released Ruby
  # can be read from it.
  def self.check_ruby(version, rubies)
    raise Release::Refusal, "#{version} is not a version, which is MAJOR.MINOR.PATCH" unless version.match?(Release::NUMBER)
    return if Gem::Version.new(version) < FROZEN

    problem = ruby_problem(rubies) or return
    raise Release::Refusal, "#{version} would be 1.0.0 or later, #{problem} (doc/contributors/releasing.md)"
  end

  # Why +rubies+ are not one released Ruby, or nil when they are.
  def self.ruby_problem(rubies)
    case rubies
    in [] then "but mise.lock names no version of Ruby; run mise lock"
    in [ruby] if Gem::Version.correct?(ruby) && !Gem::Version.new(ruby).prerelease? then nil
    in [ruby] then "while mise.lock pins Ruby #{ruby}, which is not a release; pin a released Ruby first"
    else "but mise.lock names more than one version of Ruby: #{rubies.join(' and ')}"
    end
  end
  private_class_method :ruby_problem
end
