# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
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
# limit of its own. The checks then run at once, each in a process of its
# own: RuboCop over the files
# the commits change (or over every file git knows, when they change
# RuboCop's settings or its gems), the unit tests, every other test a push
# waits for (rake test:at_once), the licensing of the
# files they change (or of every file git knows, when they change the
# licenses or their settings), Alibi's check of the places where a check is
# switched off, CrossLint's check of how files relate, Steep when they change typed code or its
# signatures, Cutter's check of the changelog when they change it or
# Cutter's settings, api:check when they change sig/ or the changelog, the
# check of a generated file when they change it or what writes it, and
# the gate's C++ check that needs no build, when they
# change Lota's C++ or what writes or checks it. clang-tidy takes minutes
# and is CI's to run (rake cpp). red_before_green, over the unit
# tests they add or change, puts other commits' code in the checkout it
# runs in, so it has one of its own. The tests, the licensing, Alibi, and
# CrossLint always run: nobody has to say which tests a change can affect.
# Once every check has passed, coverage:check reads what the tests recorded,
# within the same limit.
#
# When the checks run out of time, either one of them has become slow, or
# the computer was busy with other work. The first stops the push, and the
# second doesn't, or nobody could push from a busy computer. Headroom tells
# them apart.
class PushCheck
  # One check: the rake task by +name+, and how many seconds it has, once
  # the time is up, to end by itself and say what it didn't finish.
  Step = Data.define(:name, :grace) do
    def initialize(name:, grace: 0) = super
  end

  # The exit status of a check, and of rake push_check, that found no
  # fault but ran out of time: sysexits.h's EX_TEMPFAIL.
  UNFINISHED = 75

  # The variable that has the time, on the monotonic clock, when a check
  # that has a grace has to stop.
  ENDS = "LOTA_PUSH_CHECK_ENDS"

  # Every test but the unit tests, which names those it didn't finish.
  TESTS = Step.new(name: "test:at_once:built", grace: 10)

  # The check of what the tests ran, which starts once they have ended.
  COVERAGE = Step.new(name: "coverage:check")

  # What builds what the tests load.
  BUILD = Step.new(name: "push_check:build")

  # The seconds the build may take, which only a hang does.
  BUILD_LIMIT = 60 * 60

  # The seconds the checks may take, since a push waits for them.
  LIMIT = 60

  # Seconds between two looks at the checks that are running.
  POLL = 0.05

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

  # The checks that each file a task generates is as the task writes it.
  GENERATED_STEPS = {
    BINDINGS => Step.new(name: "bindings:check"),
    ENGINE_LISTS => Step.new(name: "engine:sources:check"),
  }.freeze

  # A change that can change what the licensing check finds in a file that
  # did not change: the REUSE tool's settings, the texts of the licenses, or
  # how a Ruby file's header is laid out.
  LICENSING = %r{\A(?:REUSE\.toml\z|LICENSES/|tasks/ruby_header\.rb\z)}

  # A change that can break Lota's API, which sig/ declares, or take away
  # the entry that marks a break.
  API = %r{\A(?:sig/|CHANGELOG\.md\z)}

  # A change that can stop or spoil a release: what Cutter takes each
  # release's version and notes from, or its settings.
  RELEASING = %r{\A(?:CHANGELOG\.md|\.config/cutter\.yml)\z}

  # A change to what the tests may leave unrun.
  FLOORS = %r{\A\.config/coverage/}

  # The check of a change to the changelog or Cutter's settings.
  CHANGELOG_STEP = Step.new(name: "lint:changelog")

  # The check of each place where a check is switched off, which reads every
  # file in about a second.
  ALIBI_STEP = Step.new(name: "lint:alibi")

  # The check of the rules about how files relate, which reads the files it
  # names in about a second.
  CROSSLINT_STEP = Step.new(name: "lint:crosslint")

  # The check of a change to Lota's C++, whatever it changes, since it reads
  # every file in about a second.
  CPP_STEP = Step.new(name: "cpp:format")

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
      *(Step.new(name: "steep") if @changed.any? { |path| path.match?(TYPED) }),
      *(CHANGELOG_STEP if @changed.any? { |path| path.match?(RELEASING) }),
      *(Step.new(name: "coverage:floors[#{@range}]") if @changed.any? { |path| path.match?(FLOORS) }),
      *api_check,
      *generated_checks,
      *(CPP_STEP if @changed.any? { |path| path.match?(CPP) }),
      Step.new(name: "red_before_green:apart[#{@range}]"),
    ]
  end

  # What RuboCop inspects: every file git knows when the commits change
  # its settings or its gems, else the files they change that git knows. RuboCop
  # itself, with --force-exclusion, keeps only its own targets among them.
  def linted
    (@linter_changed || @changed.any? { |path| path.match?(LINT_SETTINGS) }) ? @known : @changed & @known
  end

  # Builds what the tests load, then runs every check at once, each started
  # with +start+, which takes the check and the time its time is up, and
  # answers a Gate::Child, and COVERAGE once they have passed. Writes to
  # +out+ what each printed and how long it took as it ends. When one fails,
  # ends those running and answers :failed. Answers :passed when all passed,
  # and when some ran out of time, :unfinished if +headroom+, a callable that
  # answers a Headroom, finds the computer too busy for them, else :failed.
  # +clock+ has the time in seconds as +now+, and +pause+ waits the seconds
  # it is given.
  def run(out:, clock:, pause: Kernel.method(:sleep), headroom: Headroom.method(:measure), &)
    late = run_within(BUILD_LIMIT, [BUILD], out:, clock:, pause:, &)
    return :failed unless late
    return hung(out) unless late.empty?

    ends = clock.now + LIMIT
    late = run_within(LIMIT, steps, out:, clock:, pause:, &)
    return :failed unless late

    late = late.empty? ? run_within(ends - clock.now, [COVERAGE], out:, clock:, pause:, &) : [*late, COVERAGE]
    return :failed unless late

    late.empty? ? :passed : out_of_time(late, headroom.call, out)
  end

  # Runs +steps+ at once for +limit+ seconds. Answers those that ran out of
  # time, or nil when one failed.
  private def run_within(limit, steps, out:, clock:, pause:, &start)
    out.puts "push_check: running #{steps.map(&:name).join(', ')}"
    started = clock.now
    running = steps.to_h { |step| [step, start.call(step, started + limit)] }
    late = []
    until running.empty?
      ended = running.reject { |_step, child| child.status.nil? || child.open? }
      ended.each do |step, child|
        running.delete(step)
        how = outcome(child.status)
        out.puts "\n#{child.output.chomp}", "push_check: #{step.name} #{how} in #{format('%.1f', clock.now - started)}s"
        return nil if how == "failed"

        late << step if how == "ran out of time"
      end
      late.concat(end_late(running, clock.now - started - limit, out))
      pause.call(POLL) if ended.empty?
    end
    late
  ensure
    running&.each_value(&:end_group)
  end

  private def outcome(status)
    return "passed" if status.success?

    (status.exitstatus == UNFINISHED) ? "ran out of time" : "failed"
  end

  # Ends the checks among +running+ whose time, and grace, was up +over+
  # seconds ago, and takes them out of it. Writes what each printed, whose
  # last lines can say what it was doing. Answers their Steps.
  private def end_late(running, over, out)
    running.select { |step, _child| over >= step.grace }.each do |step, child|
      out.puts "\n#{child.output.chomp}", "push_check: #{step.name} was still running"
      child.end_group
      running.delete(step)
    end.keys
  end

  private def hung(out)
    out.puts "push_check: ended #{BUILD.name}, still running after #{BUILD_LIMIT} seconds, the most allowed."
    :failed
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

  # The check that CHANGELOG.md marks each break of the API, at the commit
  # the range ends at.
  private def api_check
    return [] unless @changed.any? { |path| path.match?(API) }

    [Step.new(name: "api:check[#{@range.split('..').last}]")]
  end

  private def generated_checks
    GENERATED_STEPS.filter_map { |paths, step| step if @changed.any? { |path| path.match?(paths) } }
  end

  # The licensing check, of what the REUSE tool finds and of the headers
  # rake reuse:normalize_ruby would rewrite, which reads the whole project
  # only when the commits change what it judges every file by.
  private def licensing
    (@changed.any? { |path| path.match?(LICENSING) }) ? "reuse:lint" : "reuse:changed[#{@range}]"
  end
end
