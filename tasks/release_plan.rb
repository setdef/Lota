# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "release"

# The decisions CI makes when it releases (doc/contributors/releasing.md):
# before a run builds its gems, which version its commit would release as,
# so the gems carry it; and once every job has passed, what the release
# job does for that commit. Each is a pure function of what the caller
# read from git, CHANGELOG.md, sig/, and GitHub, so the tests can ask it
# every case.
module ReleasePlan
  # Raised when the release must not go ahead.
  Refusal = Release::Refusal

  # The first version CI does not release on its own.
  BY_HAND = Gem::Version.new("1.0.0")

  # The version a commit releases as, or nil, and why.
  class Decision < Data.define(:version, :reason); end

  # What the release job does, and why.
  class Action < Data.define(:name, :reason); end

  # The version CI releases a commit as, when it picks it on its own. +previous+
  # is the version of the newest release tag before the commit, or nil;
  # +covering+, the release tags on the commit or after it; +entries+, the
  # CHANGELOG.md entries the commit adds since +previous+ (Release#added);
  # +breaks+, what ApiDiff found sig/ removes or changes since +previous+;
  # +rubies+, the versions of Ruby the commit pins.
  #
  # The next PATCH, or the next MINOR when an entry says Breaking:.
  # Nothing when a release already holds the commit, when no release tag
  # is fetched, when the commit adds no entry, or from 1.0.0 on, which is
  # released by hand. Refuses an API break that no entry says is one.
  def self.decide(previous:, covering:, entries:, breaks:, rubies:)
    return Decision.new(nil, "#{covering.last} already releases this commit") if covering.any?
    return Decision.new(nil, "no release tag comes before this commit; fetch the tags") unless previous
    return Decision.new(nil, "CHANGELOG.md's [Unreleased] adds nothing since v#{previous}") if entries.empty?
    return Decision.new(nil, "#{previous} is 1.0.0 or later, which is released by hand") if Gem::Version.new(previous) >= BY_HAND

    major, minor, patch = previous.split(".").map(&:to_i)
    version, reason = if Changelog.breaking?(entries)
      ["#{major}.#{minor + 1}.0", "[Unreleased] adds a Breaking: entry since v#{previous}"]
    else
      raise Refusal, unmarked(previous, breaks) unless breaks.empty?

      ["#{major}.#{minor}.#{patch + 1}", "[Unreleased] adds entries since v#{previous}, none of them Breaking:"]
    end
    check_ruby(version, rubies)
    Decision.new(version, reason)
  end

  # Checks +tag+, pushed by hand, as a release of its commit, and returns
  # its version. The arguments are #decide's. Refuses a tag that is not v
  # and MAJOR.MINOR.PATCH, one not newer than +previous+, a commit that
  # adds nothing, an API break no entry marks, a Breaking: entry released
  # without the bump SemVer asks of it, and 1.0.0 or later unless +rubies+ are one
  # released version.
  def self.check_tag(tag:, previous:, entries:, breaks:, rubies:)
    number = tag.delete_prefix("v")
    raise Refusal, "#{tag} is not a release tag, which is v and MAJOR.MINOR.PATCH" unless tag.match?(Release::TAG)
    raise Refusal, "#{tag} is not newer than v#{previous}" if previous && Gem::Version.new(number) <= Gem::Version.new(previous)
    raise Refusal, "CHANGELOG.md's [Unreleased] adds nothing#{" since v#{previous}" if previous} for #{tag} to release" if entries.empty?

    breaking = Changelog.breaking?(entries)
    raise Refusal, unmarked(previous, breaks) unless breaking || breaks.empty?
    raise Refusal, "[Unreleased] has a Breaking: entry, which #{tag} releases without a #{major?(previous) ? 'MAJOR' : 'MINOR'} bump" if
      breaking && previous && !bumped?(previous, number)

    check_ruby(number, rubies)
    number
  end

  # Checks that a commit marks what it breaks, and returns what it found.
  # The arguments are #decide's. Refuses an API break no entry marks, and a
  # clone with no release tag, which leaves nothing to compare with.
  def self.check_api(previous:, entries:, breaks:)
    raise Refusal, "no release tag comes before this commit; fetch the tags" unless previous
    return "sig/ removes and changes nothing of Lota's API since v#{previous}" if breaks.empty?
    raise Refusal, unmarked(previous, breaks) unless Changelog.breaking?(entries)

    "sig/ breaks Lota's API since v#{previous}, and CHANGELOG.md's [Unreleased] has a Breaking: entry"
  end

  # Refuses +version+ 1.0.0 or later unless +rubies+, the versions of Ruby
  # the commit pins, are one released version: a 1.0 freezes Lota's API, and
  # ships only on a released Ruby (doc/contributors/releasing.md). A commit
  # whose pin names none, or more than one, is refused too, since no released
  # Ruby can be read from it.
  def self.check_ruby(version, rubies)
    return if Gem::Version.new(version) < BY_HAND

    problem = ruby_problem(rubies) or return
    raise Refusal, "#{version} would be 1.0.0 or later, #{problem} (doc/contributors/releasing.md)"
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

  # What the release job does for the gems of +built+, the version this
  # run stamped into them, on commit +sha+, once every job passed: +tagged+
  # is the commit v+built+ already points at, or nil; +released+, whether
  # GitHub has a release of it; +decision+, #decide asked again now, with
  # the tags as they are.
  #
  # :tag_and_publish:: Tag +sha+, then publish.
  # :publish:: The tag is there, on +sha+; publish.
  # :done:: Tagged and published already; do nothing again.
  # :skip:: Release nothing: this run built no release, or a release made
  #         since it began holds the commit, or gives its version.
  #
  # Refuses when the tag points at another commit, since a tag never
  # moves, and when a release exists without its tag.
  def self.publish(built:, sha:, tagged:, released:, decision:)
    return Action.new(:skip, "this run built no release: #{decision.reason}") unless built

    tag = "v#{built}"
    raise Refusal, "#{tag} already tags #{tagged}, not #{sha}; a pushed tag never moves" if tagged && tagged != sha
    return Action.new(released ? :done : :publish, "#{tag} tags #{sha}") if tagged
    raise Refusal, "GitHub has a release #{tag}, but there is no tag #{tag}" if released
    return Action.new(:skip, "this run built #{built}, but now #{decision.reason}") unless decision.version == built

    Action.new(:tag_and_publish, decision.reason)
  end

  private_class_method def self.unmarked(previous, breaks)
    "sig/ removes or changes Lota's API since v#{previous}, and CHANGELOG.md's [Unreleased] has no **Breaking:** entry. " \
      "Add one for each, or restore the API:\n#{breaks.map { |line| "  #{line}\n" }.join}"
  end

  private_class_method def self.major?(previous)
    previous && Gem::Version.new(previous) >= BY_HAND
  end

  private_class_method def self.bumped?(previous, number)
    old_major, old_minor = previous.split(".").map(&:to_i)
    major, minor = number.split(".").map(&:to_i)
    major?(previous) ? major > old_major : major > old_major || minor > old_minor
  end
end
