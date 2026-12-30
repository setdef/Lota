# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "release"

# Lota's rule for 1.0.0 (doc/contributors/releasing.md), which Cutter
# doesn't know: it freezes Lota's API, so it ships only on the Ruby it will
# live on, a released one.
module ReleaseRuby
  # The first version the rule is for.
  FROZEN = Gem::Version.new("1.0.0")

  # Refuses +version+ 1.0.0 or later unless +rubies+, the versions of Ruby
  # its commit pins (Release#rubies), are one released version. A commit
  # whose pin names none, or more than one, is refused too, since no released
  # Ruby can be read from it.
  def self.check(version, rubies)
    return if Gem::Version.new(version) < FROZEN

    problem = problem(rubies) or return
    raise Release::Refusal, "#{version} is 1.0.0 or later, #{problem} (doc/contributors/releasing.md)"
  end

  # Why +rubies+ are not one released Ruby, or nil when they are.
  def self.problem(rubies)
    case rubies
    in [] then "but mise.lock names no version of Ruby; run mise lock"
    in [ruby] if Gem::Version.correct?(ruby) && !Gem::Version.new(ruby).prerelease? then nil
    in [ruby] then "while mise.lock pins Ruby #{ruby}, which is not a release; pin a released Ruby first"
    else "but mise.lock names more than one version of Ruby: #{rubies.join(' and ')}"
    end
  end
  private_class_method :problem
end
