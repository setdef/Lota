# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The checks of one push as they run (PushCheck), each in a process of its
# own, in the order a Plan gives. It writes what it starts and how each
# ends, and one that fails ends the others.
class CheckRun
  # How a check ended that found no fault but ran out of time: sysexits.h's
  # EX_TEMPFAIL.
  UNFINISHED = 75

  # Seconds between two looks at the checks that are running.
  POLL = 0.05

  # What runs, in what order, and for how long. +build+ starts first, with
  # the checks +beside+ it, and has +build_limit+ seconds. The checks
  # +after+ it start once it has passed, and from then every check has
  # +limit+ seconds. +last+ starts once every other has passed.
  Plan = Data.define(:build, :beside, :after, :last, :build_limit, :limit)

  # [out] Where it says what it does.
  # [clock] Has the time in seconds as +now+.
  # [pause] Waits the seconds it is given.
  # [start] Takes a Step and the time its time is up, and answers a
  #         Gate::Child.
  def initialize(out:, clock:, pause:, &start)
    @out = out
    @clock = clock
    @pause = pause
    @start = start
    @running = {}
    @late = []
    @failed = false
  end

  # Runs +plan+. Answers the Steps that ran out of time, in the order they
  # did, with +last+ among them when it could not run, or nil when a check
  # failed or the build hung.
  def run(plan)
    return unless build(plan)

    check(plan)
    @late unless @failed
  ensure
    stop
  end

  # Builds, beside the checks that need no build. A check that fails stops
  # the rest, but not the build, which one cut short could leave with
  # half-written files. Answers whether it built and no check has failed.
  private def build(plan)
    start([plan.build, *plan.beside], @clock.now + plan.build_limit)
    wait(@clock.now + plan.build_limit, awaited: plan.build)
    return !@failed unless @late.include?(plan.build)

    @out.puts "push_check: ended #{plan.build.name}, still running after #{plan.build_limit} seconds, the most allowed."
    false
  end

  # Runs what waited for the build, and +last+ once all of them have passed.
  private def check(plan)
    ends = @clock.now + plan.limit
    start(plan.after, ends)
    wait(ends)
    return if @failed
    return @late << plan.last unless @late.empty?

    start([plan.last], ends)
    wait(ends)
  end

  private def start(steps, ends)
    @out.puts "push_check: running #{steps.map(&:name).join(', ')}"
    steps.each { |step| @running[step] = [@start.call(step, ends), @clock.now] }
  end

  # Waits until +awaited+, or every check that is running when it is nil,
  # has ended, ending those still running at +ends+. A check that fails ends
  # every other but +awaited+.
  private def wait(ends, awaited: nil)
    while awaited ? @running.key?(awaited) : !@running.empty?
      ended = @running.select { |_step, (child, _started)| child.status && !child.open? }
      ended.each { |step, (child, started)| take(step, child, started, awaited) }
      end_late(@clock.now - ends)
      @pause.call(POLL) if ended.empty?
    end
  end

  # Ends every check still running but +except+.
  private def stop(except: nil)
    @running.reject { |step, _| step == except }.each do |step, (child, _started)|
      child.end_group
      @running.delete(step)
    end
  end

  private def take(step, child, started, awaited)
    # A check that another's failure ended has nothing left to say.
    return unless @running.delete(step)

    how = outcome(child.status)
    @out.puts "\n#{child.output.chomp}", "push_check: #{step.name} #{how} in #{format('%.1f', @clock.now - started)}s"
    @late << step if how == "ran out of time"
    return unless how == "failed"

    @failed = true
    stop(except: awaited)
  end

  private def outcome(status)
    return "passed" if status.success?

    (status.exitstatus == UNFINISHED) ? "ran out of time" : "failed"
  end

  # Ends the checks whose time, and grace, was up +over+ seconds ago. Writes
  # what each printed, whose last lines can say what it was doing.
  private def end_late(over)
    @running.select { |step, _| over >= step.grace }.each do |step, (child, _started)|
      @out.puts "\n#{child.output.chomp}", "push_check: #{step.name} was still running"
      child.end_group
      @running.delete(step)
      @late << step
    end
  end
end
