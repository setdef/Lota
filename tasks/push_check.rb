# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"

# The checks the pre-push hook runs over the commits it pushes (rake
# push_check[RANGE]): those that take seconds and build nothing, the same
# on Linux, macOS, and Windows, so a push is checked alike wherever its
# hook runs, and, for a push that changes C++, the gate's C++ checks over
# what it changes. They show the commits broke nothing they reach; CI's
# quick gate (rake quick_gate) and the gate check the rest after the push.
#
# They run at once, each in a process of its own: RuboCop over the files
# the commits change (or over every file git knows, when they change
# RuboCop's settings or its gems), the unit tests, the licensing of the
# files they change (or of every file git knows, when they change the
# licenses or their settings), Steep when they change typed code or its
# signatures, and, when they change Lota's C++ or what writes or checks
# it, rake cpp:changed, which configures the build clang-tidy reads where
# clang-tidy can run (tasks/cpp.rake). Then red_before_green runs alone
# over the unit tests they add or change, since it puts each commit's
# parent's code in the checkout that the others read. The unit tests and
# the licensing always run, so a push is never let through having checked
# nothing.
class PushCheck
  # One check: the rake task by +name+, the +tools+ of mise.toml's it needs
  # beyond the hook's own, and whether it has to run +alone+, after the
  # checks that read the files it changes.
  class Step < Data.define(:name, :tools, :alone)
    def self.new(name:, tools: [], alone: false) = super
  end

  # Seconds between two looks at the checks that are running.
  POLL = 0.05

  # A change that can change what Steep finds.
  TYPED = %r{\A(?:lib/|sig/|Steepfile\z|rbs_exceptions\.rb\z|Gemfile\.lock\z)}

  # A change that can change what RuboCop finds in a file that did not
  # change: its settings, Lota's own cops, or its gems.
  LINT_SETTINGS = %r{\A(?:\.rubocop\.yml\z|lib/lota/rubocop(?:/|\.rb\z)|Gemfile\.lock\z)}

  # A change that can change what the gate finds in Lota's C++: the C++
  # itself under ext/, written or generated, the generator that writes the
  # bindings, clang-format's and clang-tidy's settings, the approved NOLINT
  # comments, and the tasks that run those checks.
  CPP = %r{\A(?:ext/.+\.(?:c|cc|cpp|cxx|m|mm|h|hh|hpp|hxx)\z|ext/\.clang-(?:format|tidy)\z|tasks/bindings/|
    tasks/(?:cpp_gates\.rb|cpp\.rake|lint\.rb)\z|cpp_exceptions\.rb\z)}x

  # A change that can change what the REUSE tool finds in a file that did
  # not change: its settings, or the texts of the licenses.
  LICENSING = %r{\A(?:REUSE\.toml\z|LICENSES/)}

  # The tools mise.toml pins that the C++ checks run: clang-format,
  # clang-tidy, and CMake and Ninja, which configure the build whose
  # compilation database clang-tidy reads.
  CPP_TOOLS = %w[cmake ninja pipx:clang-format pipx:clang-tidy].freeze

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
  def self.of(root, range) = new(range:, changed: changes(root, range), known: known(root))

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
  def initialize(range:, changed:, known:)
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
      *(Step.new(name: "cpp:changed[#{@range}]", tools: CPP_TOOLS) if @changed.any? { |path| path.match?(CPP) }),
      Step.new(name: "red_before_green:unit[#{@range}]", alone: true),
    ]
  end

  # What RuboCop inspects: every file git knows when the commits change
  # its settings, else the files they change that git knows. RuboCop
  # itself, with --force-exclusion, keeps only its own targets among them.
  def linted
    (@changed.any? { |path| path.match?(LINT_SETTINGS) }) ? @known : @changed & @known
  end

  # Starts each check with +start+, which answers a Gate::Child: those
  # that can run at once, then each of the others alone. Writes to +out+
  # what each printed and how long it took as it ends. When one fails, ends
  # the others, starts no more, and answers false; answers true when every
  # check passed. +clock+ has the time in seconds as +now+, and +pause+
  # waits the seconds it is given.
  def run(out:, clock:, pause: Kernel.method(:sleep), &start)
    together, alone = steps.partition { |step| !step.alone }
    [together, *alone.map { |step| [step] }].all? { |batch| run_at_once(batch, out, clock, pause, start) }
  end

  private def run_at_once(batch, out, clock, pause, start)
    out.puts "push_check: running #{batch.map(&:name).join(', ')}"
    started = clock.now
    running = batch.to_h { |step| [step, start.call(step)] }
    until running.empty?
      ended = running.reject { |_step, child| child.status.nil? || child.open? }
      ended.each do |step, child|
        running.delete(step)
        passed = child.status.success?
        out.puts "\n#{child.output.chomp}", "push_check: #{step.name} #{passed ? 'passed' : 'failed'} " \
          "in #{format('%.1f', clock.now - started)}s"
        return false unless passed
      end
      pause.call(POLL) if ended.empty?
    end
    true
  ensure
    running&.each_value(&:end_group)
  end

  # The licensing check, which reads the whole project only when the
  # commits change what it judges every file by.
  private def licensing
    (@changed.any? { |path| path.match?(LICENSING) }) ? "reuse:lint" : "reuse:changed[#{@range}]"
  end
end
