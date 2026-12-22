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
# In order: RuboCop over the files the commits change (or over every file
# git knows, when they change RuboCop's settings or its gems), the unit
# tests, the licensing of the files they change (or of every file git
# knows, when they change the licenses or their settings), Steep when they change
# typed code or its signatures, red_before_green over the unit tests they
# add or change, and last, when they change Lota's C++ or what writes or
# checks it, rake cpp:changed, which configures the build clang-tidy
# reads where clang-tidy can run (tasks/cpp.rake). The unit tests
# and the licensing always run, so a push is never let through having
# checked nothing.
class PushCheck
  # One check: the rake task, or RuboCop, by +name+, with the +files+
  # RuboCop inspects and the +tools+ of mise.toml's it needs beyond the
  # hook's own.
  class Step < Data.define(:name, :files, :tools)
    def self.new(name:, files: [], tools: []) = super
  end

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

  # How the hook runs +step+ when it needs tools of its own: the
  # environment and the command for Kernel#system, or nil to run it in
  # this process. The hook runs under mise x with only the tools its
  # other checks use (.githooks/pre-push), so a step with +tools+ runs
  # under a mise x that has them too, which installs those missing; a
  # push that changes no C++ waits for none of them.
  def self.command(step, env)
    return if step.tools.empty? || !env["LOTA_UNDER_MISE"]

    [
      { "MISE_ENABLE_TOOLS" => [env["MISE_ENABLE_TOOLS"], *step.tools].compact.join(",") },
      ["mise", "x", "--", "bundle", "exec", "rake", step.name],
]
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
  def initialize(range:, changed:, known:)
    @range = range
    @changed = changed
    @known = known
  end

  # The checks, in the order they run. RuboCop runs only when there is a
  # file for it, since given none it would inspect every file there.
  def steps
    [
      *(Step.new(name: "rubocop", files: linted) unless linted.empty?),
      Step.new(name: "test:unit"),
      Step.new(name: licensing),
      *(Step.new(name: "steep") if @changed.any? { |path| path.match?(TYPED) }),
      Step.new(name: "red_before_green:unit[#{@range}]"),
      *(Step.new(name: "cpp:changed[#{@range}]", tools: CPP_TOOLS) if @changed.any? { |path| path.match?(CPP) }),
    ]
  end

  # Runs each check with +perform+, which answers whether it passed, and
  # says on +out+ how long each took, stopping at the first that fails.
  # Answers whether every check passed. +clock+ answers the time in
  # seconds, with #next.
  def run(out:, clock:, &perform)
    steps.all? do |step|
      out.puts "push_check: #{step.name}#{" (#{step.files.size} files)" if step.name == 'rubocop'}"
      started = clock.next
      passed = perform.call(step)
      out.puts "push_check: #{step.name} #{passed ? 'passed' : 'failed'} in #{format('%.1f', clock.next - started)}s"
      passed
    end
  end

  # The licensing check, which reads the whole project only when the
  # commits change what it judges every file by.
  private def licensing
    (@changed.any? { |path| path.match?(LICENSING) }) ? "reuse:lint" : "reuse:changed[#{@range}]"
  end

  # What RuboCop inspects: every file git knows when the commits change
  # its settings, else the files they change that git knows. RuboCop
  # itself, with --force-exclusion, keeps only its own targets among them.
  private def linted
    (@changed.any? { |path| path.match?(LINT_SETTINGS) }) ? @known : @changed & @known
  end
end
