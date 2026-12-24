# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "etc"
require "rbconfig"
require_relative "gate"
require_relative "test_pool"

# How much of a computer its other work leaves for Lota's checks, so that
# checks that ran out of time on a busy computer can be told from a check
# that has become slow (PushCheck).
#
# It is measured, rather than read from the system's load figures, which
# differ on each system and count the checks' own work: for a second, one
# process for each core does nothing but compute, and each reports the
# share of that second it got. The system shares the cores among them and
# the other programs as it shared them among the checks. So it has to be
# measured once the checks have ended.
#
# [processor] The share of its cores' time the computer gave, from 0 to 1.
# [processes] How many test processes may run at once, by the memory that
#             is free and LOTA_JOBS.
# [most] How many the cores alone would allow.
class Headroom < Data.define(:processor, :processes, :most)
  # The least share of the processor's time that leaves the checks theirs. Of
  # the computers they were timed on without other work, the slowest, a
  # Windows one, took 48 of the 60 seconds, with a build that had nothing to
  # do. With less than three quarters of a computer, 60 seconds can be too
  # few for checks that are as fast as ever.
  PROCESSOR = 0.75

  # The least share of the test processes its cores can run that leaves the
  # checks their time. With 13 to 16 of 24, on x64 Windows, the checks passed
  # within the 60 seconds. With fewer than half, nothing shows that they fit.
  PROCESSES = 0.5

  # The seconds the measuring processes may take in all. They compute for
  # one, and a computer that can't start them sooner is busy.
  LIMIT = 15

  # What each measuring process runs.
  COMPUTE = <<~RUBY
    times = -> { [Process::CLOCK_PROCESS_CPUTIME_ID, Process::CLOCK_MONOTONIC].map { |clock| Process.clock_gettime(clock) } }
    computed, started = times.call
    nil until times.call.last - started >= 1
    now = times.call
    print((now.first - computed) / (now.last - started))
  RUBY

  # The Headroom of this computer now.
  def self.measure(cores: Etc.nprocessors)
    new(processor: processor(cores), processes: TestPool.workers, most: TestPool.workers(env: {}, memory: nil))
  end

  private_class_method def self.processor(cores)
    children = Array.new(cores) { Gate::Child.new([RbConfig.ruby, "--disable=gems", "-e", COMPUTE]) }
    deadline = Gate.now + LIMIT
    children.sum { |child| child.finish_by(deadline) ? child.output.to_f : 0.0 } / cores
  ensure
    children&.each { |child| child.end_group(grace: 0) if child.status.nil? }
  end

  # Whether it leaves the checks the time they need.
  def enough? = processor >= PROCESSOR && processes >= most * PROCESSES

  # What the computer's other work did, as the end of a sentence.
  def to_s
    memory = "memory for #{processes} of the #{most} test processes its cores can run" if processes < most
    ["left the checks #{(processor * 100).round}% of its processor time", memory].compact.join(", and ")
  end
end
