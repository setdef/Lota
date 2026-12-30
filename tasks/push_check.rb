# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "check_run"
require_relative "headroom"
require_relative "locked_gems"

# The checks the pre-push hook runs over the commits it pushes (rake
# push_check[RANGE]), the same on Linux, macOS, and Windows, so a push is
# checked alike wherever its hook runs. They show the commits broke nothing
# they reach; CI's quick gate (rake quick_gate) and the gate check the rest
# after the push.
#
# First it builds what the tests load, which takes seconds on a computer
# that has built Lota and many minutes on one that hasn't, so it has a
# limit of its own. The checks that load nothing the build makes start with
# it, and those that do once it has passed, so that the checks take as
# little as they can beyond the build. They all run at once, each in a
# process of its own: RuboCop over the files the commits change (or over
# every file git knows, when they change RuboCop's settings or its gems),
# the unit tests, every other test a push waits for (rake test:at_once), the
# licensing of the files they change (or of every file git knows, when they
# change the licenses or their settings), Alibi's check of the places where
# a check is switched off, CrossLint's check of how files relate, Cutter's
# check of the changelog, the workflows, and the files that state the
# version, and those of TRIGGERS whose paths they change. clang-tidy takes
# minutes and is CI's to run (rake cpp). red_before_green, over the unit
# tests they add or change, puts other commits' code in the checkout it
# runs in, so it has one of its own. The tests, the licensing, Alibi,
# CrossLint, and Cutter's check always run: nobody has to say which tests a
# change can affect. Once every check has passed, coverage:check reads what
# the tests recorded. The checks have their limit from when the build ends.
#
# When the checks run out of time, either one of them has become slow, or
# the computer was busy with other work. The first stops the push, and the
# second doesn't, or nobody could push from a busy computer. Headroom tells
# them apart.
class PushCheck
  # One check: the rake task by +name+, how many seconds it has, once the
  # time is up, to end by itself and say what it didn't finish, and whether
  # it +loads_build+, what the build makes, and so waits for it.
  Step = Data.define(:name, :grace, :loads_build) do
    def initialize(name:, grace: 0, loads_build: false) = super
  end

  # A check that a push gets when its commits change one of +paths+, which a
  # Regexp matches. In +name+, <tt>%<range>s</tt> stands for the commits, and
  # <tt>%<tip>s</tt> for the last of them.
  Trigger = Data.define(:paths, :name, :loads_build) do
    def initialize(paths:, name:, loads_build: false) = super

    # Whether +changed+, the paths of a push, call for this check.
    def pulled_by?(changed) = changed.any? { |path| path.match?(paths) }

    # The Step that checks the commits +range+, up to +tip+.
    def step(range:, tip:) = Step.new(name: format(name, range:, tip:), loads_build:)
  end

  # The exit status of a check, and of rake push_check, that found no
  # fault but ran out of time.
  UNFINISHED = CheckRun::UNFINISHED

  # The variable that has the time, on the monotonic clock, when a check
  # that has a grace has to stop.
  ENDS = "LOTA_PUSH_CHECK_ENDS"

  # Every test but the unit tests, which names those it didn't finish.
  TESTS = Step.new(name: "test:at_once:built", grace: 10, loads_build: true)

  # The check of what the tests ran, which starts once they have ended.
  COVERAGE = Step.new(name: "coverage:check")

  # What builds what the tests load.
  BUILD = Step.new(name: "push_check:build")

  # The seconds the build may take, which only a hang does.
  BUILD_LIMIT = 60 * 60

  # The seconds the checks may take, since a push waits for them.
  LIMIT = 60

  # A change that can change what Steep finds.
  TYPED = %r{\A(?:lib/|sig/|Steepfile\z|Gemfile\.lock\z)}

  # A change that can change what RuboCop finds in a file that did not
  # change: its settings and those they inherit, or Lota's own cops. Its
  # gems can too (linter).
  LINT_SETTINGS = %r{\A(?:\.rubocop\.yml\z|vendor/goodcop/|lib/lota/rubocop(?:/|\.rb\z))}

  # A change that can change what the gate finds in Lota's C++: the C++
  # itself under ext/, written or generated, the generator that writes the
  # bindings, clang-format's and clang-tidy's settings, and the tasks that run
  # those checks.
  CPP = %r{\A(?:ext/.+\.(?:c|cc|cpp|cxx|m|mm|h|hh|hpp|hxx)\z|ext/\.clang-(?:format|tidy)\z|tasks/bindings/|
    tasks/(?:cpp_gates\.rb|cpp\.rake)\z)}x

  # A change that can change what rake bindings:generate writes, or a file
  # it wrote: LÖVE's source, the generator, the lists it reads, or the
  # clang-format it lays the C++ out with.
  BINDINGS = %r{\A(?:vendor/love\z|tasks/bindings[/.]|tasks/engine_sources\.rb\z|ext/lota/bindings\.rb\z|
    binding_exceptions\.rb\z|ext/\.clang-format\z|ext/lota/native/generated/|sig/lota/native/generated\.rbs\z|
    lib/lota/error_message/names\.rb\z|lib/lota/rubocop/rule_four_methods\.rb\z|mise\.(?:toml|lock)\z)}x

  # A change that can change what rake engine:sources writes, or a list it
  # wrote: LÖVE's source, the task, or the CMake that evaluates LÖVE's.
  ENGINE_LISTS = %r{\A(?:vendor/love\z|tasks/engine_sources(?:\.rb|_windows\.cmake)\z|tasks/engine\.rake\z|
    ext/lota/engine/sources_\w+\.cmake\z|mise\.(?:toml|lock)\z)}x

  # A change that can change what the licensing check finds in a file that
  # did not change: the REUSE tool's settings, the texts of the licenses, or
  # how a Ruby file's header is laid out.
  LICENSING = %r{\A(?:REUSE\.toml\z|LICENSES/|tasks/ruby_header\.rb\z)}

  # A change that can break Lota's API, which sig/ declares, or take away
  # the entry that marks a break.
  API = %r{\A(?:sig/|CHANGELOG\.md\z)}

  # A change that can put 1.0.0 or later on a Ruby that isn't released.
  RUBY = %r{\A(?:lib/lota/version\.rb|mise\.lock)\z}

  # A change that can change what RubyCritic finds: the Ruby and the
  # signatures it reads, its settings, or its gems.
  CRITIQUED = %r{\A(?:lib/|sig/|\.rubycritic\.yml\z|Gemfile\.lock\z)}

  # A change that can change what actionlint finds: a workflow, or an action
  # of Lota's that one passes inputs to.
  WORKFLOWS = %r{\A\.github/(?:workflows/|actions/|actionlint\.ya?ml\z)}

  # A change to what the tests may leave unrun.
  FLOORS = %r{\A\.config/coverage/}

  # The check of what Cutter releases by, the changelog and the workflows
  # among it, which reads those files in about a second.
  CUTTER_STEP = Step.new(name: "lint:cutter")

  # The check of each place where a check is switched off, which reads every
  # file in about a second.
  ALIBI_STEP = Step.new(name: "lint:alibi")

  # The check of the rules about how files relate, which reads the files it
  # names in about a second.
  CROSSLINT_STEP = Step.new(name: "lint:crosslint")

  # The checks that only a push that changes what they read gets.
  TRIGGERS = [
    Trigger.new(paths: TYPED, name: "steep"),
    Trigger.new(paths: CRITIQUED, name: "rubycritic"),
    Trigger.new(paths: WORKFLOWS, name: "lint:workflows"),
    Trigger.new(paths: FLOORS, name: "coverage:floors[%<range>s]"),
    Trigger.new(paths: API, name: "api:check[%<tip>s]"),
    Trigger.new(paths: RUBY, name: "release:ruby[%<tip>s]"),
    Trigger.new(paths: BINDINGS, name: "bindings:check"),
    Trigger.new(paths: ENGINE_LISTS, name: "engine:sources:check"),
    Trigger.new(paths: CPP, name: "cpp:format"),
  ].freeze

  # The check of +range+ in the checkout at +root+.
  def self.of(root, range)
    before, after = range.split("..", 2).map { |revision| linter(root, revision) }
    new(range:, changed: changes(root, range), known: known(root), linter_changed: before != after)
  end

  # RuboCop's gems and those they depend on, as Gemfile.lock at +revision+
  # pins them, or nil where there is no Gemfile.lock.
  private_class_method def self.linter(root, revision)
    lock, _error, status = Open3.capture3("git", "show", "#{revision}:Gemfile.lock", chdir: root)
    LockedGems.closure(lock, /\Arubocop(?:-|\z)/) if status.success?
  end

  # The paths the commits of +range+ change in the checkout at +root+,
  # those they delete among them, since a file that is gone can break one
  # that stays. A rename changes both its paths.
  def self.changes(root, range)
    git(root, "diff", "--name-only", "-z", "--no-renames", range).split("\0")
  end

  # The paths of the files git knows in the checkout at +root+, tracked
  # or staged.
  def self.known(root) = git(root, "ls-files", "-z", "--cached").split("\0")

  private_class_method def self.git(root, *args)
    output, status = Open3.capture2("git", "-c", "core.quotePath=false", *args, chdir: root)
    raise ArgumentError, "git #{args.first} failed in #{root}" unless status.success?

    output
  end

  # [range] The commits, as git rev-list takes them.
  # [changed] The paths they change or delete.
  # [known] The paths git knows.
  # [linter_changed] Whether they change RuboCop's gems.
  def initialize(range:, changed:, known:, linter_changed: false)
    @linter_changed = linter_changed
    @range = range
    @changed = changed
    @known = known
  end

  # The checks. RuboCop runs only when there is a file for it, since given
  # none it would inspect every file there.
  def steps
    [
      *(Step.new(name: "rubocop:changed[#{@range}]") unless linted.empty?),
      Step.new(name: "test:unit"),
      TESTS,
      Step.new(name: licensing),
      ALIBI_STEP,
      CROSSLINT_STEP,
      CUTTER_STEP,
      *TRIGGERS.select { |trigger| trigger.pulled_by?(@changed) }.map { |trigger| trigger.step(range: @range, tip:) },
      Step.new(name: "red_before_green:apart[#{@range}]"),
    ]
  end

  # What RuboCop inspects: every file git knows when the commits change
  # its settings or its gems, else the files they change that git knows. RuboCop
  # itself, with --force-exclusion, keeps only its own targets among them.
  def linted
    (@linter_changed || @changed.any? { |path| path.match?(LINT_SETTINGS) }) ? @known : @changed & @known
  end

  # The CheckRun::Plan of these checks: one that loads what the build makes
  # waits for it, and COVERAGE reads what every check recorded.
  def plan
    after, beside = steps.partition(&:loads_build)
    CheckRun::Plan.new(build: BUILD, beside:, after:, last: COVERAGE, build_limit: BUILD_LIMIT, limit: LIMIT)
  end

  # Builds what the tests load and runs every check, as plan orders them,
  # each started with +start+, which takes the check and the time its time
  # is up, and answers a Gate::Child. Writes to +out+ what each printed and
  # how long it took as it ends. When one fails, ends those running, but
  # lets the build finish, and answers :failed. Answers :passed when all
  # passed, and when some ran out of time, :unfinished if +headroom+, a
  # callable that answers a Headroom, finds the computer too busy for them,
  # else :failed. +clock+ has the time in seconds as +now+, and +pause+
  # waits the seconds it is given.
  def run(out:, clock:, pause: Kernel.method(:sleep), headroom: Headroom.method(:measure), &)
    late = CheckRun.new(out:, clock:, pause:, &).run(plan)
    return :failed unless late

    late.empty? ? :passed : out_of_time(late, headroom.call, out)
  end

  # Says what +late+, the checks that ran out of time, mean for the push,
  # by what +headroom+ the computer has with the checks ended.
  private def out_of_time(late, headroom, out)
    names = late.map(&:name).join(", ")
    out.puts "\npush_check: #{LIMIT} seconds were too few for #{names}. With the checks ended, this computer's other work " \
      "#{headroom}."
    unless headroom.enough?
      out.puts "push_check: so the computer was too busy, and no check that finished found a fault. " \
        "NOT CHECKED: #{names}. CI checks it after the push."
      return :unfinished
    end

    out.puts "push_check: so a check has become slow, and needs fixing like a failing test: make #{names} faster. " \
      "If other work ended a moment ago, push again."
    :failed
  end

  # The commit the range ends at.
  private def tip = @range.split("..").last

  # The licensing check, of what the REUSE tool finds and of the headers
  # rake reuse:normalize_ruby would rewrite, which reads the whole project
  # only when the commits change what it judges every file by.
  private def licensing
    (@changed.any? { |path| path.match?(LICENSING) }) ? "reuse:lint" : "reuse:changed[#{@range}]"
  end
end
