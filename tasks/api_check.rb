# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "release"

# Whether each break of Lota's API at a commit is accounted for
# (doc/contributors/releasing.md): marked in CHANGELOG.md, or said by a
# commit to break no game. A release's version comes from the changelog, so
# a break that nobody marked would go out as a version that says nothing
# broke.
#
# A break is matched with an entry by name, since one breaking entry says
# nothing of the next break. So the check gives the same answer for a push,
# for the run of a commit, and for a release, whatever commits each brings.
module ApiCheck
  # The trailer by which a commit says that a change breaks no game, and the
  # form its value takes: names, separated by commas, and the reason.
  # Nobody has to take it back, since the next release ends its use.
  TRAILER = "Not-breaking"
  WAIVER = /\A(?<names>\S.*?)\s+\((?<reason>.*\S.*)\)\z/

  # The names that +waivers+, the values of TRAILER, list. Refuses a value
  # that isn't in WAIVER's form.
  def self.waived(waivers)
    waivers.flat_map do |waiver|
      match = waiver.match(WAIVER) or
        raise Release::Refusal, "a commit has a malformed trailer, #{TRAILER}: #{waiver}; write #{TRAILER}: NAME, NAME (reason)"
      match[:names].split(/,\s*/)
    end
  end

  # Returns what the check found, or raises Release::Refusal. +previous+ is
  # the version of the newest release tag before the commit, or nil;
  # +entries+, the CHANGELOG.md entries the commit adds since
  # (Release#added); +breaks+, each ApiDiff::Break since; +waivers+, the
  # values of TRAILER in the commits since. Refuses a break that is neither
  # marked nor waived, and a clone with no release tag, which leaves nothing
  # to compare with.
  def self.verdict(previous:, entries:, breaks:, waivers: [])
    raise Release::Refusal, "no release tag comes before this commit; fetch the tags" unless previous

    names = waived(waivers)
    return "sig/ removes and changes nothing of Lota's API since v#{previous}" if breaks.empty?

    left = unaccounted(breaks) { |name| names.include?(name) || marked?(name, Changelog.breaking(entries)) }
    raise Release::Refusal, unmarked(previous, left) unless left.empty?

    "sig/ removes or changes #{breaks.size} names of Lota's API since v#{previous}, each marked in CHANGELOG.md or said to break nothing"
  end

  # Those of +breaks+ whose name the block doesn't account for. What was in
  # a class or module that is gone went with it.
  private_class_method def self.unaccounted(breaks)
    known, left = breaks.partition { |broken| yield broken.name }
    gone = known.select { |broken| broken.how == "removed" }.map(&:name)
    left.reject { |broken| gone.any? { |name| broken.name.match?(/\A#{Regexp.escape(name)}(?:::|[.# ])/) } }
  end

  # Whether the code in one of +entries+ has +name+: its last part, such as
  # pause, and the class or module it is in, such as Audio, as in
  # `Lota::Audio.stop` and `pause`.
  def self.marked?(name, entries)
    owners, member = split(name)
    entries.any? do |entry|
      code = entry.text.scan(/`([^`]+)`/).flatten
      owners.all? { |owner| code.any?(/\b#{owner}\b/) } && (member.nil? || code.any?(called(member)))
    end
  end

  # The class or module that +name+ is in and its last part, or, of an
  # include, such as "Lota::Mesh includes Lota::Object", the two modules.
  private_class_method def self.split(name)
    modules = name.split(/ \w+ /)
    return [modules.map { |part| part[/\w+\z/] }, nil] if modules.size > 1

    owner, member = name.split(/::|[.#]/).last(2)
    [[owner], member]
  end

  # Matches +member+ where it stands for the method, class, or constant: after
  # what it is in, or alone. In render_to(canvas) and canvas.render_to, canvas
  # is a variable. Nor is size in size=, and a writer may be written as it is
  # called, with a space.
  private_class_method def self.called(member)
    word = Regexp.escape(member.delete_suffix("="))
    ending = member.end_with?("=") ? /\s*=(?![=~>])/ : /(?![\w?!]|\s*=(?![=~>]))/
    /(?:\A(?!#{word}\.)|[.#]|::)#{word}#{ending}/
  end

  # What to say of +breaks+ that nobody accounted for.
  private_class_method def self.unmarked(previous, breaks)
    "sig/ removes or changes these names of Lota's API since v#{previous}, and no **Breaking:** entry in CHANGELOG.md's " \
      "[Unreleased] has them:\n#{breaks.map { |broken| "  #{broken}\n" }.join}" \
      "For each, write a **Breaking:** entry with the name in backticks, such as `Lota::Audio.pause`, or restore the API. " \
      "If the change can't break a game, say so in a trailer of the commit: #{TRAILER}: #{breaks.first.name} (reason)"
  end
end
