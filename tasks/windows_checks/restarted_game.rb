# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "tmpdir"
require_relative "lota_program"

module WindowsChecks
  # Whether each run of test/games/restart, which restarts twice and then
  # quits with status 3, reads the value that the run before it chose, in
  # the process of the first, since a game restarts in its process
  # (Lota::Restart).
  class RestartedGame
    # What the runs read: nothing, and then what the game's arguments name.
    VALUES = ["nil", '"café\nline"', '[1.0, {"name" => "ada"}]'].freeze

    def initialize(commands: Open3, out: $stdout)
      @commands = commands
      @out = out
    end

    def run
      runs = play
      @out.puts runs
      values = runs.map { |line| line[/ restart=(.*) verbose=/, 1] }
      raise Failure, "the runs read #{values.join(', ')}, not #{VALUES.join(', ')}" unless values == VALUES

      processes = runs.map { |line| line[/ pid=(\d+)/, 1] }.uniq
      raise Failure, "the runs had processes of their own: #{processes.join(', ')}" if processes.size > 1
    end

    # The line that each run of the game logs as it loads.
    private def play
      Dir.mktmpdir("lota-restart-") do |folder|
        log = File.join(folder, "log")
        output, status = LotaProgram.run("restart", "chain", "string", "table", commands: @commands,
          environment: { "LOTA_RESTART_LOG" => log })
        @out.puts output
        raise Failure, "lota ended with another status than 3 (#{status})" unless status.exitstatus == 3

        File.readlines(log, chomp: true, encoding: Encoding::UTF_8).grep(/\Aload /)
      end
    end
  end
end
