# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "push_check"

# What .githooks/pre-push runs: the checks a push needs, over what the
# push brings. For each ref git is about to update (it names them on the
# hook's standard input, one "local_ref local_sha remote_ref remote_sha"
# line each) it runs rake push_check over the commits the push adds
# (tasks/push_check.rb), and fails the push, with the reason, when a
# check fails, when the working tree, which the checks read, holds
# anything but the commit pushed, before they run or after, or when a ref
# it pushes by name, such as HEAD or a branch, names another commit after.
#
# Over HTTPS git reads that name again once the hook ends, and sends what
# it names by then. So a hook that runs this one in another checkout of
# the commit has to compare the names in the clone that pushes itself:
# these checks see only the checkout they run in.
#
# The checks run here, in the clone that pushes, and are the same on
# Linux, macOS, and Windows: they build what the tests load and run a smoke
# tier, and should take about a minute. CI's quick gate (rake quick_gate)
# and the gate check the rest after the push.
# Pushing a tag, deleting a ref, and LOTA_PREPUSH=skip run nothing; the
# last is for emergencies. git push --no-verify skips the hook itself, as
# git always allows.
class PrePush
  # What git writes for a ref that does not exist.
  ZERO = "0" * 40

  # Whether the checks run, by LOTA_PREPUSH's value.
  MODES = { "" => :here, "skip" => :skip }.freeze

  # One line of the hook's standard input.
  Push = Data.define(:local_ref, :local_sha, :remote_ref, :remote_sha) do
    # True when the push removes the remote ref.
    def delete? = local_sha == ZERO

    # True when the push creates the remote ref.
    def create? = remote_sha == ZERO

    # True when the push updates a tag.
    def tag? = remote_ref.start_with?("refs/tags/")
  end

  # Runs a command in this clone: rake tasks, unless given another.
  #
  # git runs the hook with GIT_DIR set, and in a linked worktree more of
  # the variables that point git at a repository. A check that runs git
  # in a repository of its own, as many of Lota's tests do in a temporary
  # one, would reach the pushing clone through them instead. So rake runs
  # without any of the variables git rev-parse --local-env-vars lists, as
  # git itself clears them before it runs a command in a submodule.
  class LocalRunner
    # [repository] Where rake runs.
    # [env] The hook's environment, which rake gets without git's.
    # [command] What runs, before its arguments.
    def initialize(repository, env: ENV, command: %w[bundle exec rake])
      @repository = repository
      @env = env
      @command = command
    end

    # The command, for Kernel#system, that runs with +args+.
    def command(args) = [*@command, *args]

    # The environment rake runs in.
    def environment
      local, status = Open3.capture2("git", "rev-parse", "--local-env-vars")
      raise ArgumentError, "git rev-parse --local-env-vars failed" unless status.success?

      @env.to_h.except(*local.split)
    end

    # Runs rake +args+ here and returns its exit status.
    def run(args)
      system(environment, *command(args), chdir: @repository, unsetenv_others: true) ? 0 : ($?.exitstatus || 1)
    end
  end

  # What the hook asks of the clone it runs in.
  class Git
    def initialize(repository)
      @repository = repository
    end

    # Whether the clone has the commit +sha+.
    def known?(sha) = Open3.capture2e("git", "cat-file", "-e", "#{sha}^{commit}", chdir: @repository).last.success?

    # Whether HEAD has a commit that no ref of the remote +remote+ holds.
    def unpushed?(remote)
      output, status = capture("rev-list", "-n", "1", "HEAD", "--not", "--remotes=#{remote}")
      !status.success? || !output.strip.empty?
    end

    # What in the working tree differs from the commit +sha+, as a phrase
    # for a refusal, or nil when nothing does: another commit checked out,
    # or a file changed, removed, or added that git does not ignore. What
    # a build leaves untracked inside a submodule doesn't count.
    def difference_from(sha)
      head = resolve("HEAD")
      return "HEAD is #{head[0, 12]}, not #{sha[0, 12]}" unless head == sha

      paths = capture!("status", "--porcelain", "-z", "--no-renames", "--ignore-submodules=untracked").split("\0")
      "#{paths.map { |line| line[3..] }.join(', ')} not as #{sha[0, 12]} has it" unless paths.empty?
    end

    # The commit +ref+ names, or nil.
    def resolve(ref)
      output, status = capture("rev-parse", "--verify", "--quiet", "#{ref}^{commit}")
      output.strip if status.success?
    end

    private def capture(*) = Open3.capture2("git", "-c", "core.quotePath=false", *, chdir: @repository)

    # The output of git +args+, or ArgumentError with what git said when
    # it fails, so that the refusal says why.
    private def capture!(*args)
      output, error, status = Open3.capture3("git", "-c", "core.quotePath=false", *args, chdir: @repository)
      raise ArgumentError, "git #{args.first} failed: #{error.strip}" unless status.success?

      output
    end
  end

  # Parses the hook's standard input into its Pushes.
  def self.pushes(input)
    input.each_line.filter_map do |line|
      fields = line.split
      Push.new(*fields) if fields.size == 4
    end
  end

  # [input] The hook's standard input.
  # [output] Where it says what it does.
  # [env] The environment.
  # [git] The clone, a Git.
  # [repository] Where the checks run from.
  # [local] What runs rake tasks here: #run(args) answering an exit status.
  # [clock] Answers the time in seconds, with #next.
  # [remote] The remote git pushes to, the hook's first argument.
  def initialize(input:, output:, env:, git:, repository:, local: nil, clock: nil, remote: "origin")
    @input = input
    @remote = remote
    @output = output
    @env = env
    @git = git
    @local = local || LocalRunner.new(repository, env:)
    @clock = clock || Enumerator.new { |y| loop { y << Process.clock_gettime(Process::CLOCK_MONOTONIC) } }
  end

  # Whether the checks run, from LOTA_PREPUSH: :here or :skip.
  def mode
    value = @env.fetch("LOTA_PREPUSH", "")
    MODES.fetch(value) { raise ArgumentError, "LOTA_PREPUSH is #{value.inspect}; leave it unset, or use skip" }
  end

  # The commit +push+ starts from: the remote ref's old tip when this
  # clone has it, else origin/trunk's, or, in a clone that holds no
  # origin/trunk, the remote's default branch's.
  def base(push)
    return push.remote_sha unless push.create? || !@git.known?(push.remote_sha)

    @git.resolve("origin/trunk") || @git.resolve("origin/HEAD") or
      raise ArgumentError, "origin/trunk names no commit; run git fetch origin"
  end

  # Runs the checks for each push; returns the hook's exit status.
  def run
    return skipped("LOTA_PREPUSH=skip is set") if mode == :skip

    pushes = self.class.pushes(@input)
    return nothing_to_push if pushes.empty?

    checked = pushes.reject { |push| push.delete? || push.tag? }
    return skipped("nothing but tags or deletions") if checked.empty?

    check(checked)
  rescue ArgumentError => e
    refuse(e.message)
  end

  # git runs the hook with no refs when the push brings nothing, so no refs
  # pass when the remote holds HEAD. When it does not, a hook that runs this
  # one, such as a global hook in core.hooksPath, has most likely read the
  # refs first, and passing would check nothing.
  private def nothing_to_push
    if @git.unpushed?(@remote)
      return refuse("git gave the hook no refs, but HEAD has commits #{@remote} lacks; " \
        "a hook that runs this one may have read them first")
    end

    say "nothing to push: #{@remote} holds HEAD"
    0
  end

  private def skipped(why)
    say "skipped, #{why}"
    0
  end

  # Runs the checks for each of +pushes+, and returns the hook's exit
  # status. It reads every pushed name before the first check starts.
  private def check(pushes)
    named = pushes.to_h { |push| [push.local_ref, @git.resolve(push.local_ref)] }
    return 1 unless pushes.all? { |push| here(push) }

    moved, = named.find { |name, commit| @git.resolve(name) != commit }
    return 0 unless moved

    refuse("#{moved} names another commit than when the checks began, and git may send that one")
  end

  # Runs rake push_check over the commits +push+ adds, in a working tree
  # that holds exactly the commit it pushes, before and after. The checks
  # read the working tree, so anything else there would be checked in the
  # commit's place.
  private def here(push)
    args = ["push_check[#{base(push)}..#{push.local_sha}]"]
    name = "rake #{args.first}"
    return false unless holds?(push, "commit it or set it aside")

    say "#{name} (here)"
    started = @clock.next
    status = @local.run(args)
    say "#{name} #{status.zero? ? 'passed' : 'failed'} in #{format('%.1f', @clock.next - started)}s"
    return refuse("#{name} failed") && false unless status.zero?

    holds?(push, "it changed while the checks ran")
  end

  # Whether the working tree holds the commit +push+ pushes; refuses the
  # push, with +hint+, when it doesn't.
  private def holds?(push, hint)
    difference = @git.difference_from(push.local_sha) or return true

    refuse("#{difference}, so the checks don't cover what git would send; #{hint}") && false
  end

  private def refuse(why)
    say "push refused: #{why}. Fix it and push again " \
      "(git push --no-verify skips the hook, LOTA_PREPUSH=skip is for emergencies)."
    1
  end

  # Writes +text+ as the hook's own line, and answers true.
  private def say(text)
    @output.puts "pre-push: #{text}"
    @output.flush
    true
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  repository = Dir.pwd
  exit(PrePush.new(input: $stdin, output: $stdout, env: ENV, git: PrePush::Git.new(repository), repository:,
    remote: ARGV.fetch(0, "origin")).run)
end
