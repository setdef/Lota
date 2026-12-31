# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../../test/coverage_recorder"
require_relative "check"

module WindowsChecks
  # What a file of tests did, in a Ruby of its own: what it +printed+, how it
  # ended (nil when its time ran out), and how many +seconds+ it took.
  class TestFileRun < Data.define(:file, :printed, :status, :seconds)
    # The most seconds that a file may take.
    BUDGET = 900

    # Runs +file+ as Minitest's task does, with its tests' names and times and
    # Minitest's +options+, and keeps what it printed at +log+. RUBYLIB has
    # lib, as Bundler's setup puts the gemspec's lib on the load path of
    # every Ruby that a test starts.
    #
    # [processes] Starts a process, watches it, and has the time.
    # [commands] Ends the process, and each that it started.
    def self.of(file, log:, options: [], environment: ENV, processes: Process, commands: Kernel)
      started = processes.clock_gettime(Process::CLOCK_MONOTONIC)
      rubyopt = CoverageRecorder.rubyopt(environment.fetch("RUBYOPT", nil), env: environment)
      variables = { "RUBYLIB" => File.join(ROOT, "lib"), "RUBYOPT" => rubyopt }
      pid = processes.spawn(variables, RbConfig.ruby, "-w", "-Ilib", "-Itest", file, "--verbose", *options,
        chdir: ROOT, in: File::NULL, out: log, err: %i[child out])
      waiter = processes.detach(pid)
      late = waiter.join(BUDGET).nil?
      commands.system("taskkill", "/T", "/F", "/PID", pid.to_s, %i[out err] => File::NULL) if late
      status = waiter.value
      # A Ruby on Windows writes its lines with CRLF.
      printed = File.binread(log).force_encoding(Encoding::UTF_8).scrub.delete("\r")
      seconds = processes.clock_gettime(Process::CLOCK_MONOTONIC) - started
      new(file:, printed:, status: (status unless late), seconds:)
    end

    # Whether every test that it ran passed. A Ruby that ends before its
    # tests do prints no summary, whatever its status.
    def passed? = (status&.success? && summary&.include?(" 0 failures, 0 errors")) || false

    # Minitest's counts, or how a run without them ended.
    def ending = summary || status&.inspect || "out of time"

    # Each test that skipped, with its reason.
    def skips = printed.scan(/^\s*\d+\) Skipped:\n(.+)\n(.+)$/).map { |test, reason| "#{file}: #{test} #{reason}" }

    # The run in a line, and the end of what one that failed printed.
    def to_s
      line = "== #{file}: #{passed? ? 'passed' : 'FAILED'} in #{seconds.round}s, #{ending}\n"
      passed? ? line : line + printed.lines.last(60).join
    end

    private def summary = printed[/^\d+ runs, \d+ assertions, \d+ failures, \d+ errors, \d+ skips$/]
  end
end
