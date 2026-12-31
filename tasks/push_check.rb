# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "check_run"
require_relative "locked_gems"

# The checks the pre-push hook runs over the commits it pushes (rake
# push_check[RANGE]), the same on Linux, macOS, and Windows, so a push is
# checked alike wherever its hook runs. They are a smoke tier, which shows
# in about a minute that the commits didn't break Lota outright; CI's quick
# gate (rake quick_gate) and the gate run everything else after the push,
# the rest of the tests, the coverage floors, the parity games, the
# sanitized suite, clang-tidy, and the checks of the packaged gem among it.
#
# First it builds what the tests load, which takes seconds on a computer
# that has built Lota and many minutes on one that hasn't, so it has a
# limit of its own. The checks that load nothing the build makes start with
# it, and those that do once it has passed, so that the checks take as
# little as they can beyond the build. They all run at once, each in a
# process of its own: RuboCop over the files the commits change (or over
# every file git knows, when they change RuboCop's settings or its gems),
# the unit tests, the test files the commits add or change with those that
# show Lota loads, opens a window, and runs a game, and those that compare
# a list with Lota's files (rake test:smoke:built),
# the licensing of the files they change (or of every file git knows, when
# they change the licenses or their settings), Alibi's check of the places
# where a check is switched off, CrossLint's check of how files relate,
# Cutter's check of the changelog, the workflows, and the files that state
# the version, and those of TRIGGERS whose paths they change.
# red_before_green, over the unit tests they add or change, puts other
# commits' code in the checkout it runs in, so it has one of its own. The
# tests, the licensing, Alibi, CrossLint, and Cutter's check always run.
# The checks have their limit from when the build ends.
#
# The build and the checks should take no longer than TARGET together. A
# slower push still goes out, once each check has run to its end, and the
# last lines say that it was slow.
class PushCheck
  # One check: the rake task by +name+, and whether it +loads_build+,
  # what the build makes, and so waits for it.
  Step = Data.define(:name, :loads_build) do
    def initialize(name:, loads_build: false) = super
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

  # What builds what the tests load.
  BUILD = Step.new(name: "push_check:build")

  # The seconds the build may take, which only a hang does.
  BUILD_LIMIT = 60 * 60

  # The seconds the checks may take after the build, which only a hang does:
  # ten times what they should take.
  LIMIT = 10 * 60

  # The seconds the build and the checks should take, since whoever pushes
  # waits for them.
  TARGET = 60

  # A change that can change what Steep finds.
  TYPED = %r{\A(?:lib/|sig/|Steepfile\z|Gemfile\.lock\z)}

  # A change that can change what RuboCop finds in a file that did not
  # change: its settings and those they inherit, or Lota's own cops. Its
  # gems can too (linter).
  LINT_SETTINGS = %r{\A(?:(?:.+/)?\.rubocop\.yml\z|vendor/goodcop/|lib/lota/rubocop(?:/|\.rb\z))}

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
    binding_exceptions\.rb\z|ext/\.clang-format\z|ext/lota/native/generated/|sig/_internal/lota/native/generated\.rbs\z|
    lib/lota/error_message/names\.rb\z|lib/lota/rubocop/rule_four_methods\.rb\z|mise\.(?:toml|lock)\z)}x

  # A change that can change what rake engine:sources writes, or a list it
  # wrote: LÖVE's source, the task, or the CMake that evaluates LÖVE's.
  ENGINE_LISTS = %r{\A(?:vendor/love\z|tasks/engine_sources(?:\.rb|_windows\.cmake)\z|tasks/engine\.rake\z|
    ext/lota/engine/sources_\w+\.cmake\z|mise\.(?:toml|lock)\z)}x

  # A change that can change what the licensing check finds in a file that
  # did not change: the REUSE tool's settings, the texts of the licenses, or
  # how a Ruby file's header is laid out.
  LICENSING = %r{\A(?:REUSE\.toml\z|LICENSES/|tasks/ruby_header\.rb\z)}

  # A change that can break Lota's API, which sig/ declares outside of
  # sig/_internal/, or take away the entry that marks a break.
  API = %r{\A(?:sig/(?!_internal/)|CHANGELOG\.md\z)}

  # A change that can put 1.0.0 or later on a Ruby that isn't released.
  RUBY = %r{\A(?:lib/lota/version\.rb|mise\.lock)\z}

  # A change that can make sig/ and what Ruby says of lib/ and the extension
  # disagree: either of them, what writes or builds the extension, or the
  # tasks that compare them.
  METHODS = %r{\A(?:lib/|sig/|ext/|vendor/love\z|tasks/(?:bindings[/.]|rbs_parity\.rb\z|signature_sides\.rb\z|steep\.rake\z)|Gemfile\.lock\z)}

  # A change that can leave something without documentation: what RDoc
  # reads, by the Rakefile, or its gem.
  DOCUMENTED = %r{\A(?:lib/.+\.rb\z|sig/|README\.rdoc\z|Rakefile\z|\.rdoc_options\z|Gemfile\.lock\z)}

  # A change that can leave a doc comment off its signature: the Ruby, the
  # signatures, what RDoc leaves out, and Conveyance's settings and pin.
  MOVABLE = %r{\A(?:lib/|sig/|\.rdoc_options\z|\.config/conveyance/|mise\.(?:toml|lock)\z)}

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
    Trigger.new(paths: METHODS, name: "rbs:parity:built", loads_build: true),
    Trigger.new(paths: DOCUMENTED, name: "rdoc:coverage"),
    Trigger.new(paths: MOVABLE, name: "lint:conveyance"),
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
      Step.new(name: "test:smoke:built[#{@range}]", loads_build: true),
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
  # waits for it.
  def plan
    after, beside = steps.partition(&:loads_build)
    CheckRun::Plan.new(build: BUILD, beside:, after:, build_limit: BUILD_LIMIT, limit: LIMIT)
  end

  # Builds what the tests load and runs every check, as plan orders them,
  # each started with +start+, which takes the check and answers a
  # Gate::Child. Writes to +out+ what each printed and how long it took as
  # it ends, and at the end whether the push was slow. A check that fails
  # doesn't stop the others, but no check that loads what the build makes
  # starts once the build has failed. Answers whether all passed. +clock+
  # has the time in seconds as +now+, and +pause+ waits the seconds it is
  # given.
  def run(out:, clock:, pause: Kernel.method(:sleep), &)
    started = clock.now
    seconds = CheckRun.new(out:, clock:, pause:, &).run(plan) or return false

    report(seconds, clock.now - started, out)
    true
  end

  # Says how long each check took, by +seconds+, the slowest first, and
  # whether +total+, the wait for all of them, was longer than TARGET.
  private def report(seconds, total, out)
    out.puts "", "push_check: how long each took:"
    seconds.sort_by { |_step, took| -took }.each { |step, took| out.puts format("  %7.1fs  %s", took, step.name) }
    return if total <= TARGET

    out.puts "push_check: the build and the checks took #{total.round} seconds, more than the #{TARGET} a push " \
      "should wait. Unless this computer is busy with other work, or hadn't built Lota, that needs fixing, as " \
      "work of its own."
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
