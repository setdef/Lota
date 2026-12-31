# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "etc"
require "rbconfig"
require "tmpdir"
require_relative "gate"
require_relative "jobs"
require_relative "test_end"

# Runs test files at once, in several processes (rake test:at_once). Each
# process runs a batch of files, since starting one, which loads the engine
# and opens a window, takes longer than most files' tests. A worker that
# finishes a batch takes the next, so no split decided beforehand leaves
# one process with the slow ones.
#
# A file that would keep its process running after all the others end runs
# in slices instead, each a part of its tests in a process of its own
# (test/test_slice.rb). They start first.
class TestPool
  # The memory, in bytes, a test process that draws takes, with the game it
  # may start.
  MEMORY = 1 << 30

  # The most processes at once. On 32 threads of Windows, 32 of them
  # finished no more than two seconds sooner than 24, and each needs a
  # display on Linux.
  MOST = 24

  # Seconds between the lines that say which files are running.
  PROGRESS = 10

  # How many of the slowest processes a run names as it ends.
  SLOWEST = 3

  # How many batches there are for each worker, so that one whose batches
  # were quick takes more of them.
  BATCHES = 4

  # What one process runs: the tests of +files+, or, of a single file,
  # slice +number+ of +count+ of them.
  class Part < Data.define(:files, :number, :count)
    def self.new(files:, number: 1, count: 1) = super

    def to_s = files.join(" ") + ((count == 1) ? "" : " (#{number} of #{count})")

    # Ruby's program that runs it, for ruby -e.
    def program
      slice = %(require "test_slice"; TestSlice.install(#{number}, #{count}); ) unless count == 1
      "#{slice}#{files.map { |file| "require #{"./#{file}".dump}" }.join('; ')}"
    end
  end

  # How many processes run at once, on +cores+ and +memory+ in bytes, or
  # as many as LOTA_JOBS says.
  def self.workers(env: ENV, cores: Etc.nprocessors, memory: Jobs.memory)
    given = env.fetch("LOTA_JOBS", "")
    return Jobs.count(env:, memory:) unless given.empty?

    [cores, *(memory / MEMORY if memory), MOST].min.clamp(1, nil)
  end

  # The Parts that run +files+: the slices of those +slices+ gives a number
  # of slices, then the rest in batches for +workers+, whose files have
  # about as many bytes in each, by +size+.
  def self.parts(files, slices:, workers:, size: File.method(:size))
    sliced, whole = files.partition { |file| slices.key?(file) }
    sliced.flat_map { |file| slices_of(file, slices.fetch(file)) } + batches(whole, workers * BATCHES, size)
  end

  private_class_method def self.slices_of(file, count)
    Array.new(count) { |index| Part.new(files: [file], number: index + 1, count:) }
  end

  private_class_method def self.batches(files, count, size)
    batches = Array.new(count) { [] }
    files.sort_by { |file| [-size.call(file), file] }.each { |file| batches.min_by { |batch| batch.sum(&size) } << file }
    batches.reject(&:empty?).map { |batch| Part.new(files: batch) }
  end

  # [parts] The Parts to run, in the order they start.
  # [workers] How many run at once.
  # [displays] An X display for each worker, or none off Linux. A window
  #            that opens over another process's takes its mouse moves
  #            (tasks/gate.rb), so no two workers share one.
  # [options] Minitest's options.
  # [name] The task that runs it, which starts each line it says.
  # [environment] What each process gets beside this one's environment.
  # [out] Where it says what it does.
  # [clock] Has the time in seconds as +now+.
  def initialize(parts:, workers:, displays: [], options: [], environment: {}, name: "test:at_once", out: $stdout, clock: Gate)
    if displays.any? && displays.size < workers
      raise ArgumentError, "#{workers} workers need a display each, and there are #{displays.size}"
    end

    @parts = parts
    @workers = workers
    @displays = displays
    @options = options
    @environment = environment
    @name = name
    @out = out
    @clock = clock
  end

  # Runs every Part, prints what each that failed printed, and answers
  # whether all passed. A process passes when it exits with status 0 and got
  # to the end of its tests (TestEnd). Each process names a test as it starts
  # it, so the last one named was running when a process crashed or was
  # killed.
  def run
    @running = {}
    @failed = []
    @seconds = {}
    @lock = Mutex.new
    started = @clock.now
    waiting = @parts.each_with_object(Thread::Queue.new) { |part, queue| queue << part }.close
    threads = [Thread.new { report_progress(waiting, started) }]
    Dir.mktmpdir("lota-pool-") do |folder|
      workers = Array.new(@workers) { |worker| worker(worker, waiting, folder) }
      threads.concat(workers)
      workers.each(&:join)
    end
    report(started)
    @failed.empty?
  ensure
    # An interrupt leaves processes running, each in a group of its own,
    # and workers that would start more.
    threads&.each(&:kill)
    end_all(@running.values.map(&:last))
  end

  private def worker(worker, waiting, folder)
    environment = @environment.merge(display(worker, folder))
    Thread.new do
      while (part = waiting.pop)
        attempt(part, worker, environment, TestEnd.new(File.join(folder, "end-#{@parts.index(part)}")))
      end
    end
  end

  # The worker's display, on which no other worker moves the pointer or
  # takes the focus, so it needs no desktop input lock but one of its own.
  private def display(worker, folder)
    return {} if @displays.empty?

    { "DISPLAY" => @displays.fetch(worker), "DESKTOP_INPUT_LOCK" => File.join(folder, "desktop-input-#{worker}.lock") }
  end

  private def attempt(part, worker, environment, test_end)
    started = @clock.now
    program = "#{TestEnd::PROGRAM}; #{part.program}"
    child = Gate::Child.new([RbConfig.ruby, "-w", "-Ilib", "-Itest", "-e", program, "--", "--verbose", *@options],
      environment: environment.merge(test_end.environment))
    @lock.synchronize { @running[worker] = [part, child] }
    child.finish_by(Float::INFINITY)
    @lock.synchronize do
      @running.delete(worker)
      @seconds[part] = @clock.now - started
      ending = child.status.to_s
      ending += ", before its tests ended" if child.status.success? && !test_end.reached?
      failed(part, started, child, ending) unless child.status.success? && test_end.reached?
    end
  end

  private def failed(part, started, child, ending)
    @failed << part
    say "#{part} failed in #{seconds_since(started)}s (#{ending}):\n#{child.output.chomp}"
  end

  private def end_all(children) = children.map { |child| Thread.new { child.end_group(grace: 1) } }.each(&:join)

  private def report(started)
    say "#{@parts.size - @failed.size} of #{@parts.size} test processes passed, #{@workers} at a time, " \
      "in #{seconds_since(started)}s; the slowest: #{slowest}"
    say "failed: #{@failed.join(', ')}" unless @failed.empty?
  end

  private def report_progress(waiting, started)
    loop do
      sleep PROGRESS
      parts = @lock.synchronize { @running.values.map(&:first) }
      say "#{seconds_since(started)}s: #{waiting.size} waiting; running #{parts.join(', ')}"
    end
  end

  private def slowest
    @seconds.max_by(SLOWEST) { |_part, seconds| seconds }.map { |part, seconds| "#{part} #{format('%.1f', seconds)}s" }.join(", ")
  end

  private def seconds_since(started) = format("%.1f", @clock.now - started)

  private def say(text)
    @out.puts "#{@name}: #{text}"
    @out.flush
  end
end
