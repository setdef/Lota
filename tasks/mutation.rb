# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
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
