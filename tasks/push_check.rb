# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "locked_gems"

# The checks the pre-push hook runs over the commits it pushes (rake
# push_check[RANGE]): those that take seconds and build nothing, the same
# on Linux, macOS, and Windows, so a push is checked alike wherever its
# hook runs. They show the commits broke nothing they reach; CI's
# quick gate (rake quick_gate) and the gate check the rest after the push.
#
# They run at once, each in a process of its own: RuboCop over the files
# the commits change (or over every file git knows, when they change
# RuboCop's settings or its gems), the unit tests, the licensing of the
# files they change (or of every file git knows, when they change the
# licenses or their settings), Steep when they change typed code or its
# signatures, Cutter's check of the changelog when they change it or
# Cutter's settings, api:check when they change sig/ or the changelog, the
# check of a generated file when they change it or what writes it, and
# the gate's C++ checks that need no build, when they
# change Lota's C++ or what writes or checks it. clang-tidy takes minutes
# and is the gate's alone (rake cpp). red_before_green, over the unit
# tests they add or change, puts other commits' code in the checkout it
# runs in, so it has one of its own. The unit tests and the licensing
# always run, so a push is never let through having checked nothing.
class PushCheck
  # One check: the rake task by +name+, and the +tools+ of mise.toml's it
  # needs beyond the hook's own.
  class Step < Data.define(:name, :tools)
    def self.new(name:, tools: []) = super
  end

  # The seconds the checks may take. A push waits for them, so one that
  # waits longer has found a fault in the checks.
  LIMIT = 60

  # Seconds between two looks at the checks that are running.
  POLL = 0.05

  # A change that can change what Steep finds.
  TYPED = %r{\A(?:lib/|sig/|Steepfile\z|rbs_exceptions\.rb\z|Gemfile\.lock\z)}

  # A change that can change what RuboCop finds in a file that did not
  # change: its settings and those they inherit, or Lota's own cops. Its
  # gems can too (linter).
  LINT_SETTINGS = %r{\A(?:\.rubocop\.yml\z|vendor/goodcop/|lib/lota/rubocop(?:/|\.rb\z))}

  # A change that can change what the gate finds in Lota's C++: the C++
  # itself under ext/, written or generated, the generator that writes the
  # bindings, clang-format's and clang-tidy's settings, the approved NOLINT
  # comments, and the tasks that run those checks.
  CPP = %r{\A(?:ext/.+\.(?:c|cc|cpp|cxx|m|mm|h|hh|hpp|hxx)\z|ext/\.clang-(?:format|tidy)\z|tasks/bindings/|
    tasks/(?:cpp_gates\.rb|cpp\.rake|lint\.rb)\z|cpp_exceptions\.rb\z)}x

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

  # The checks that each file a task generates is as the task writes it, and
  # the tools mise.toml pins that they run.
  GENERATED_STEPS = {
    BINDINGS => Step.new(name: "bindings:check", tools: %w[pipx:clang-format]),
    ENGINE_LISTS => Step.new(name: "engine:sources:check", tools: %w[cmake ninja]),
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

  # The check of such a change, and the tool mise.toml pins that it runs.
  CHANGELOG_STEP = Step.new(name: "lint:changelog", tools: %w[github:setdef/Cutter])

  # The checks of a change to Lota's C++, whatever it changes, since each
  # reads every file in about a second, and the tool mise.toml pins that
  # the first runs.
  CPP_STEPS = [Step.new(name: "cpp:format", tools: %w[pipx:clang-format]), Step.new(name: "cpp:no_nolint")].freeze

  # The environment and the command that run +step+, given +rake+, the
  # command that runs this process's rake. The hook runs under mise x with
  # only the tools its other checks use (.githooks/pre-push), so a step
  # with +tools+ runs under a mise x that has them too, which installs
  # those missing; a push that changes no C++ waits for none of them.
  def self.command(step, env, rake:)
    return [{}, [*rake, step.name]] if step.tools.empty? || !env["LOTA_UNDER_MISE"]

    [
      { "MISE_ENABLE_TOOLS" => [env["MISE_ENABLE_TOOLS"], *step.tools].compact.join(",") },
      ["mise", "x", "--", "bundle", "exec", "rake", step.name],
]
  end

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
      Step.new(name: licensing),
      *(Step.new(name: "steep") if @changed.any? { |path| path.match?(TYPED) }),
      *(CHANGELOG_STEP if @changed.any? { |path| path.match?(RELEASING) }),
      *api_check,
      *generated_checks,
      *(CPP_STEPS if @changed.any? { |path| path.match?(CPP) }),
      Step.new(name: "red_before_green:apart[#{@range}]"),
    ]
  end

  # What RuboCop inspects: every file git knows when the commits change
  # its settings or its gems, else the files they change that git knows. RuboCop
  # itself, with --force-exclusion, keeps only its own targets among them.
  def linted
    (@linter_changed || @changed.any? { |path| path.match?(LINT_SETTINGS) }) ? @known : @changed & @known
  end

  # Starts every check with +start+, which answers a Gate::Child, and
  # writes to +out+ what each printed and how long it took as it ends. When
  # one fails, or some still run after LIMIT seconds, ends those running
  # and answers false; answers true when every
  # check passed. +clock+ has the time in seconds as +now+, and +pause+
  # waits the seconds it is given.
  def run(out:, clock:, pause: Kernel.method(:sleep), &start)
    out.puts "push_check: running #{steps.map(&:name).join(', ')}"
    started = clock.now
    running = steps.to_h { |step| [step, start.call(step)] }
    until running.empty?
      ended = running.reject { |_step, child| child.status.nil? || child.open? }
      ended.each do |step, child|
        running.delete(step)
        passed = child.status.success?
        out.puts "\n#{child.output.chomp}", "push_check: #{step.name} #{passed ? 'passed' : 'failed'} " \
          "in #{format('%.1f', clock.now - started)}s"
        return false unless passed
      end
      return too_slow(running.keys, out) if !running.empty? && clock.now - started >= LIMIT

      pause.call(POLL) if ended.empty?
    end
    true
  ensure
    running&.each_value(&:end_group)
  end

  private def too_slow(steps, out)
    out.puts "push_check: ended #{steps.map(&:name).join(', ')}, still running after #{LIMIT} seconds, the most the checks " \
      "may take together. On a computer busy with other work, push again; otherwise make the check faster."
    false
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
