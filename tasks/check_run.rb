# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The checks of one push as they run (PushCheck), each in a process of its
# own, in the order a Plan gives. It writes what it starts and how each
# ends, and one that fails ends the others. Each runs to its end, however
# slow the computer is, unless it hangs.
class CheckRun
  # Seconds between two looks at the checks that are running.
  POLL = 0.05

  # What runs, and in what order. +build+ starts first, with the checks
  # +beside+ it. The checks +after+ it start once it has passed, and +last+
  # once every other has. The build may take +build_limit+ seconds, and the
  # checks +limit+ seconds after it, which only one that hangs does.
  Plan = Data.define(:build, :beside, :after, :last, :build_limit, :limit)

  # [out] Where it says what it does.
  # [clock] Has the time in seconds as +now+.
  # [pause] Waits the seconds it is given.
  # [start] Takes a Step, and answers a Gate::Child.
  def initialize(out:, clock:, pause:, &start)
    @out = out
    @clock = clock
    @pause = pause
    @start = start
    @running = {}
    @seconds = {}
    @failed = false
  end

  # Runs +plan+. Answers the seconds that each Step took, in the order they
  # ended, or nil when one failed or hung.
  def run(plan)
    build(plan)
    check(plan) unless @failed
    @seconds unless @failed
  ensure
    stop
  end

  # Builds, beside the checks that need no build. A check that fails stops
  # the rest, but not the build, which one cut short could leave with
  # half-written files.
  private def build(plan)
    start([plan.build, *plan.beside])
    wait(plan.build_limit, awaited: plan.build)
  end

  # Runs what waited for the build, and +last+ once all of them have passed.
  private def check(plan)
    start(plan.after)
    wait(plan.limit)
    return if @failed

    start([plan.last])
    wait(plan.limit)
  end

  private def start(steps)
    @out.puts "push_check: running #{steps.map(&:name).join(', ')}"
    steps.each { |step| @running[step] = [@start.call(step), @clock.now] }
  end

  # Waits until +awaited+, or every check that is running when it is nil,
  # has ended, for +limit+ seconds at most. A check that fails ends every
  # other but +awaited+.
  private def wait(limit, awaited: nil)
    ends = @clock.now + limit
    while awaited ? @running.key?(awaited) : !@running.empty?
      ended = @running.select { |_step, (child, _started)| child.status && !child.open? }
      ended.each { |step, (child, started)| take(step, child, started, awaited) }
      next unless ended.empty?
      return hung(limit) if @clock.now >= ends

      @pause.call(POLL)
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

    @seconds[step] = @clock.now - started
    passed = child.status.success?
    @out.puts "\n#{child.output.chomp}",
      "push_check: #{step.name} #{passed ? 'passed' : 'failed'} in #{format('%.1f', @seconds[step])}s"
    return if passed

    @failed = true
    stop(except: awaited)
  end

  # Ends the checks still running after +limit+ seconds. Writes what each
  # printed, whose last lines can say what it was doing.
  private def hung(limit)
    @running.each do |step, (child, _started)|
      @out.puts "\n#{child.output.chomp}",
        "push_check: ended #{step.name}, still running after #{limit} seconds, the most allowed."
    end
    @failed = true
    stop
  end
end
