# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Records which of Lota's lines and branches this process runs, for rake
# coverage (tasks/suite_coverage.rb). Ruby starts it, by record_coverage.rb,
# before a test process loads Lota, and before every Ruby that the tests
# start does, since RUBYOPT has the option and a child process inherits it.
#
# A process that is killed, or replaces itself with exec, leaves no record.
# Neither does code that runs in a Ractor: Ruby 4.1's Coverage counts what
# the main Ractor runs, and no other.
module CoverageRecorder
  # The variable that has the folder each process writes its record to.
  FOLDER = "LOTA_COVERAGE_RECORDS"

  # Ruby's option that starts the recorder.
  OPTION = "-r#{File.expand_path('record_coverage.rb', __dir__)}"

  ROOT = "#{File.expand_path('..', __dir__)}/"

  # Folders in the checkout that hold no code of Lota's but its tests.
  ELSEWHERE = %w[test/ tmp/ vendor/].map { |folder| "#{ROOT}#{folder}" }.freeze

  # RUBYOPT for a program that gets +options+ there: with the recorder too,
  # where +env+ has a FOLDER. Bundler's setup stays ahead of it, so that
  # Ruby counts nothing in Bundler.
  def self.rubyopt(options, env: ENV)
    return options if !env.key?(FOLDER) || options.to_s.include?(OPTION)

    [options, OPTION].compact.join(" ")
  end

  # +command+, an Array of a program and its arguments, with the recorder
  # ahead of them where the program is +ruby+. Ruby loads what a command
  # line's -r names before what RUBYOPT's does (Feature #21951), so a
  # library that such an -r loads is counted only so.
  def self.command(command, ruby: RbConfig.ruby)
    return command unless command.first == ruby

    [ruby, OPTION, *command.drop(1)]
  end

  # Counts from here on, and writes the record to +folder+ as the process
  # exits, after its tests, whose exit procs are registered later.
  #
  # Ruby can also count the code that a program evaluates from a String. That
  # is left off, since with it on Ruby 4.1.0-preview2 crashed in
  # Coverage.result, after the tests whose threads evaluate code in Ractors.
  def self.start(folder)
    require "coverage"
    Coverage.start(lines: true, branches: true)
    counting = Process.pid
    at_exit { finish(folder, counting) }
  end

  # Writes what +result+ answers to +folder+, if +process+, this process, is
  # +counting+, the one that started to count. A forked child inherits its
  # parent's exit procs and its counts, which are the parent's to write.
  def self.finish(folder, counting, process: Process.pid, result: Coverage.method(:result))
    write(folder, result.call) if process == counting
  end

  # Writes the record as SimpleCov keeps a run's results. It gets its name
  # once it is whole, so a process killed meanwhile leaves none.
  def self.write(folder, result)
    require "json"
    counted = result.select { |path, _| path.start_with?(ROOT) && !path.start_with?(*ELSEWHERE) }
    return if counted.empty?

    name = "#{Process.pid}-#{Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond)}"
    path = File.join(folder, name)
    File.write("#{path}.part", JSON.generate("tests" => { "coverage" => counted, "timestamp" => Time.now.to_i }))
    File.rename("#{path}.part", "#{path}.json")
  end
end
