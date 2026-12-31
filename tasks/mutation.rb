# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require "open3"
require "tmpdir"
require_relative "test_files"
require_relative "test_pool"

# A run of Poka-Yoke Mutation, pym, which changes Lota's code one defect at
# a time and reports each change that no test fails on (rake mutation).
# .config/pym/config.kdl says which code and which tests, and has the limit.
class Mutation
  # What pym's exit statuses mean, but 0.
  FAILURES = {
    1 => "the tests miss more changes to Lota's code than the limit allows (.config/pym/config.kdl); " \
      "answer the misses pym lists",
    2 => "pym couldn't finish, so it says nothing about the tests; its message says why",
  }.freeze

  MISSING = "there is no pym on the PATH; bin/setup installs it, on x86_64 Linux and on Apple silicon"

  # What pym verifies, which only ever grows: every file of lib and every
  # test but those listed here, each with why it has to stay out. So a new
  # file or test takes part, and leaving one out takes a reason
  # (test/tasks/mutation_test.rb). test/mutation_process.rb leaves out
  # single tests.
  module Scope
    CANNOT_LOAD = 'pym can\'t load a file with the comment "shareable_constant_value: literal" ' \
      "(https://github.com/setdef/PokaYokeMutation/issues/195); it is generated"

    # Each of these starts games and programs of their own, which load the
    # code as it is, so no such test can fail for a change of pym's, and
    # together they take longer than all the other tests.
    PROGRAMS = "its tests run games and programs of their own, which load the code unchanged"

    # pym changes neither, and a change to a constant runs through every test.
    CPP = "its tests check how the extension's C++ holds and releases the engine's objects"

    # The files of lib that stay out.
    FILES = {
      "lib/lota/error_message/names.rb" => CANNOT_LOAD,
      "lib/lota/rubocop/rule_four_methods.rb" => CANNOT_LOAD,
    }.freeze

    # The test files that stay out.
    TESTS = {
      "test/tasks/**/*_test.rb" => "they test Lota's Rake tasks, not lib",
      "test/parity/**/*_test.rb" => "they test the harness that compares whole games with LÖVE, which run in programs of their own",
      "test/sanitizers/**/*_test.rb" => "they corrupt memory on purpose, which only the sanitized build may run",
      "test/games/**/*_test.rb" => "a game that the tests run has its own tests and gems",
      "test/native/allocation_test.rb" => "it counts the objects a call makes, and the code that pym switches its changes with makes more",
      "test/**/left_state_test.rb" => "LeftState is off under pym (test/test_helper.rb)",
      "test/{crash_report,installed_gem}_test.rb" => PROGRAMS,
      "test/native/{binding,bundle,capture,close_modules,deprecation_drawing,forms,fuser_run,hung_process}_test.rb" => PROGRAMS,
      "test/native/{in_process_restart,lota_run,no_game_run,ractor,readme_games,refused_dialogs,thread_module}_test.rb" => PROGRAMS,
      "test/native/{compaction,gc_wall_time,memory,release_queue}_test.rb" => CPP,
      "test/native/lovetest_image_test.rb" => "it checks how the tests read a picture, which pym doesn't change",
    }.freeze

    # The two nodes of Limit::CONFIG that select what pym verifies.
    NODES = [["scope", "lib/**/*.rb", FILES], ["test-files", "test/**/*_test.rb", TESTS]].map do |node, all, left_out|
      [node, %("#{all}"), *left_out.keys.map { |pattern| %("!#{pattern}") }].join(" ")
    end.freeze

    # The other lines that Limit::CONFIG may have, none of which narrows
    # what pym verifies. Anything else, such as permit or ignore-static,
    # or a node this doesn't know, counts as selecting.
    OTHER_LINES = Regexp.union(/\Atest-runner minitest\z/, /\Aminitest \{\z/, /\A\}\z/, /\Aandon [\d.]+\z/, /\Areporters [\w -]+\z/,
      /\A(?:green-rabbit-test-timeout-minutes|timeout-factor|timeout-ms) [\d.]+\z/)

    # A permit comment that gives no reason, which pym reads after a colon.
    UNEXPLAINED_PERMIT = /#[ \t]?pym permit (?![^:\n]*:[ \t]*\S)/

    # The lines of +config+ that can select what pym verifies, which are
    # NODES when nothing else is left out.
    def self.selection(config) = config.lines.map(&:strip).grep_v(%r{\A(?://|\z)}).grep_v(OTHER_LINES)
  end

  # The limit of a run of all of lib, andon in CONFIG, which only ever goes
  # down (rake mutation:limit). pym compares a run's miss rate with it and
  # with nothing else, so this reads each value that it has had from git.
  module Limit
    CONFIG = ".config/pym/config.kdl"

    # The line of CONFIG that has the limit.
    ANDON = 'andon (\d+(?:\.\d+)?)$'

    # Fails the task when +config+, the text of CONFIG, allows more than it
    # did in a commit. +capture+ is Open3.capture2.
    def self.check(config: File.read(CONFIG), capture: Open3.method(:capture2))
      shallow = git(capture, "rev-parse", "--is-shallow-repository")
      abort "❌ mutation:limit: this clone lacks commits that may have had a lower limit; run git fetch --unshallow" if shallow.strip == "true"

      patches = git(capture, "log", "--format=", "--patch", "--no-ext-diff", "--no-textconv", "--", CONFIG)
      raised = raised(config, patches)
      abort "❌ mutation:limit: #{raised}" if raised
      puts "mutation:limit: no commit had a lower limit"
    end

    # How +config+ allows more than a line that +patches+ add, or nil.
    private_class_method def self.raised(config, patches)
      lowest = patches.scan(/^\+#{ANDON}/).map { |(rate)| Float(rate) }.min
      return unless lowest

      limit = config[/^#{ANDON}/, 1]
      return "#{CONFIG} has no limit, and a commit had #{lowest}" unless limit

      "the limit in #{CONFIG} is #{limit}, and a commit had #{lowest}; it only goes down" if Float(limit) > lowest
    end

    private_class_method def self.git(capture, *args)
      output, status = capture.call("git", *args)
      abort "❌ mutation:limit: git #{args.first} failed" unless status.success?

      output
    end
  end

  # Runs pym as rake mutation does, and fails the task as pym fails.
  def self.start(files, displays: ENV.fetch("LOTA_GATE_DISPLAYS", "").split, **)
    failure = new(files, displays:).run(**)
    abort "❌ mutation: #{failure}" if failure
  end

  # [files] The files of lib to change, or none for all that the
  #         configuration selects. The limit is for those, so a run of a
  #         few files has none.
  # [displays] An X display for each process that runs tests at once, or
  #            none off Linux.
  def initialize(files, displays:, workers: displays.size.nonzero? || TestPool.workers)
    @files = files
    @workers = workers
  end

  def command
    some = @files.empty? ? [] : ["--andon", "none", "--scope", @files.join(",")]
    ["pym", "verify", "--concurrency", @workers.to_s, *some]
  end

  # Runs pym, and answers nil, or why it failed. +system+ and +status+ are
  # Ruby's own.
  #
  # pym isn't in the Gemfile, so it starts outside the bundle, which it then
  # sets up for the tests. The processes that run them end without the
  # tests' at_exit blocks, so what they leave goes into a folder that this
  # one removes.
  def run(system: Kernel.method(:system), status: Process.method(:last_status))
    passed = Dir.mktmpdir("lota-mutation-") do |folder|
      Bundler.with_original_env { system.call(environment(folder), *command) }
    end
    return if passed
    return MISSING if passed.nil?

    FAILURES.fetch(status.call.exitstatus) { "pym ended before it finished (#{status.call})" }
  end

  # Mesa's llvmpipe draws on a thread for each processor unless told
  # otherwise, and here each processor has a process of its own that draws.
  private def environment(folder)
    TestFiles.environment.merge("LOTA_MUTATION" => "1", "DESKTOP_INPUT_QUIET" => "1", "LP_NUM_THREADS" => "1", "TMPDIR" => folder)
  end
end
