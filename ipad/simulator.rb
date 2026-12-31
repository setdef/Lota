# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Runs the iOS kit's app in new iPhone and iPad Simulators, for any game,
# as the iOS spike's simulator.rb ran its game. For each device it creates
# and boots a Simulator, installs the app, and launches it with simctl:
# two normal launches with the game's smoke settings (KIT_SMOKE_ENV,
# NAME=VALUE pairs, which simctl passes to the app as SIMCTL_CHILD_
# variables), each for up to KIT_SMOKE_SECONDS, then one idle launch with
# no settings at all. It takes Simulator screenshots on the wall clock,
# reads the app's os_log, and copies the app's data container and any
# crash report into OUT.
#
# A launch passes when no crash report appears, no line holds [BUG] (Ruby's
# report of a crash in itself), and the game quits with status 0, or the
# app is still running when its time is up; a normal launch's output must
# also match KIT_SMOKE_EXPECT, a regular expression, when one is given. A
# game that quits by itself must quit with 0, and then starts again, as
# every game that quits does on iOS; one that runs on passes by not
# crashing.
#
# ORIENTATION is portrait or landscape. simctl cannot turn a device, so for
# landscape a UI test (uitests/KitHold.m, from the xctestrun file
# KIT_XCTESTRUN) turns it and holds it turned while the launches run.
# With KIT_XCTESTRUN, devices whose names start with one of KIT_TOUCH_DEVICES
# (comma-separated) also run uitests/TouchTest.m against a launch with
# KIT_SMOKE_ENV and KIT_TOUCH_ENV, and the lines the game logged then are
# kept.
#
# Each DEVICE is a list of Simulator names separated by |, the first one
# the runtime has winning; one that starts with ? may be missing. Plain
# Ruby 2.6, so a runner's own /usr/bin/ruby runs it with nothing installed.
#
#   ruby simulator.rb APP_BUNDLE IDENTIFIER EXECUTABLE OUT ORIENTATION DEVICE...
require "fileutils"
require "json"
require "open3"

# The launches of the iOS kit's app, on the Simulators of a KitSimulator::Mac.
class KitSimulator
  USAGE = "usage: simulator.rb APP IDENTIFIER EXECUTABLE OUT portrait|landscape DEVICE..."
  # The launches with the game's smoke settings, ahead of the idle one.
  NORMAL_LAUNCHES = 2
  # The least an idle launch runs, in seconds.
  IDLE_SECONDS = 30

  # The programs, processes, and clock of the computer that has the
  # Simulators.
  class Mac
    def initialize(process: Process)
      @process = process
      @statuses = {}
    end

    # What +command+ prints. Raises when it fails.
    def capture(*command)
      output, status = Open3.capture2(*command)
      raise "#{command.join(' ')} failed" unless status.success?

      output
    end

    # What +command+ prints and whether it succeeds, with +env+ added to its
    # environment.
    def try(env, *command)
      Open3.capture2(env, *command)
    end

    # What +command+ prints on either stream.
    def output(*command)
      Open3.capture2e(*command).first
    end

    # Runs +command+ with +options+, as Kernel#system takes them.
    def run(command, options = {})
      system(*command, **options)
    end

    # Starts +command+ with +options+, as Process.spawn takes them, and
    # returns its process id.
    def start(command, options = {})
      @process.spawn(*command, **options)
    end

    # Whether the process +pid+ simctl launched still runs. A Simulator's
    # apps are processes of the Mac's, so the Mac's own kill(2) answers; the
    # Simulator's launchctl list, which an earlier harness read, sometimes
    # left out an app that was still printing, while a UI test held the
    # device turned. An app whose Ruby program has returned stays running:
    # SDL_RunApp keeps UIKit's loop going.
    def running?(pid)
      @process.kill(0, pid)
      true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end

    # Whether the child process +pid+ has ended.
    def done?(pid)
      return true if @statuses[pid]

      _, status = @process.waitpid2(pid, Process::WNOHANG)
      return false if status.nil?

      @statuses[pid] = status
      true
    end

    # Whether the ended child process +pid+ succeeded.
    def succeeded?(pid)
      @statuses.fetch(pid).success?
    end

    # Ends the child process +pid+.
    def stop(pid)
      @process.kill("TERM", pid)
      @process.wait(pid)
    end

    def now
      Time.now
    end

    def pause(seconds)
      sleep seconds
    end
  end

  # NAME=VALUE pairs, separated by spaces, as a Hash.
  def self.pairs(text)
    text.to_s.split(/\s+/).reject(&:empty?).to_h do |pair|
      name, value = pair.split("=", 2)
      abort "#{pair.inspect} is not NAME=VALUE" if value.nil? || name !~ /\A[A-Za-z_][A-Za-z0-9_]*\z/
      abort "OS_ACTIVITY_DT_MODE freezes the app's log (Host/main.m), so the kit never sets it" if name == "OS_ACTIVITY_DT_MODE"
      [name, value]
    end
  end

  # Takes the command line +arguments+ and the KIT_ variables of +env+.
  def initialize(arguments, env, mac: Mac.new)
    @bundle, @identifier, @executable, @out, @orientation, *@wanted = arguments
    abort USAGE unless %w[portrait landscape].include?(@orientation)
    @mac = mac
    @smoke_env = KitSimulator.pairs(env["KIT_SMOKE_ENV"])
    @touch_env = @smoke_env.merge(KitSimulator.pairs(env["KIT_TOUCH_ENV"]))
    expect = env["KIT_SMOKE_EXPECT"].to_s
    @expect = expect.empty? ? nil : Regexp.new(expect)
    @seconds = Integer(env.fetch("KIT_SMOKE_SECONDS", "40"))
    xctestrun = env["KIT_XCTESTRUN"].to_s
    @xctestrun = xctestrun.empty? ? nil : xctestrun
    @touch_devices = env["KIT_TOUCH_DEVICES"].to_s.split(",").map(&:strip).reject(&:empty?)
    # KIT_EXTRA_LAUNCHES: more launches after those, separated by ;, each
    # with its own NAME=VALUE pairs (not KIT_SMOKE_ENV's), for up to
    # KIT_SMOKE_SECONDS, passing as an idle launch passes.
    extra = env["KIT_EXTRA_LAUNCHES"].to_s.split(";").map(&:strip).reject(&:empty?)
    @launches = ([[:normal, @smoke_env]] * NORMAL_LAUNCHES) + [[:idle, {}]] +
      extra.map { |text| [:extra, KitSimulator.pairs(text)] }
    abort "landscape needs KIT_XCTESTRUN, the UI tests that turn the device" if @orientation == "landscape" && @xctestrun.nil?
    @results = {}
  end

  # Runs every launch on every device, writes what each came to into OUT,
  # and returns whether all passed.
  def call
    FileUtils.mkdir_p(@out)
    os = runtime
    puts "== runtime #{os['name']} (#{os['identifier']}), #{@orientation}"
    device_types(os).each { |type| on_device(os, type) }
    File.write(File.join(@out, "results-#{@orientation}.json"), JSON.pretty_generate(@results))
    puts JSON.pretty_generate(@results)
    !@results.empty? && @results.values.all? { |result| result["ok"] }
  end

  private def runtime
    runtimes = JSON.parse(@mac.capture("xcrun", "simctl", "list", "runtimes", "-j")).fetch("runtimes")
    runtimes.select { |candidate| candidate["platform"] == "iOS" && candidate["isAvailable"] }
      .max_by { |candidate| Gem::Version.new(candidate.fetch("version")) } or raise "no iOS Simulator runtime"
  end

  private def device_types(runtime)
    types = runtime.fetch("supportedDeviceTypes")
    %w[iPhone iPad].each do |family|
      puts "#{family} types on #{runtime['name']}: #{types.select { |type| type['productFamily'] == family }.map { |type| type['name'] }.join(', ')}"
    end
    @wanted.map do |group|
      optional = group.start_with?("?")
      names = group.sub(/\A\?/, "").split("|")
      found = names.map { |name| types.find { |type| type["name"] == name } }.compact.first
      raise "the runtime has none of #{names.join(', ')}" if found.nil? && !optional

      puts "no #{names.join(' or ')} on this runtime; skipped" if found.nil?
      found
    end.compact
  end

  # Creates a Simulator of +type+, runs the launches on it, and deletes it.
  # A failure there fails the device and leaves the others to run.
  private def on_device(os, type)
    name = type.fetch("name")
    slug = name.gsub(/[^A-Za-z0-9]+/, "-").sub(/-\z/, "")
    dir = File.join(@out, "#{slug}-#{@orientation}")
    FileUtils.mkdir_p(dir)
    puts "== #{name} (#{type['identifier']}), #{@orientation}"
    udid = @mac.capture("xcrun", "simctl", "create", "kit-#{slug}", type.fetch("identifier"), os.fetch("identifier")).strip
    begin
      @mac.run(["xcrun", "simctl", "bootstatus", udid, "-b"], out: File::NULL, exception: true)
      @mac.run(["xcrun", "simctl", "install", udid, @bundle], exception: true)
      hold = turn(udid, name, dir) if @orientation == "landscape"
      launches(udid, name, dir)
      if hold
        FileUtils.touch(File.join(dir, "hold-done"))
        @results["#{name} #{@orientation} hold"] = { "ok" => wait_test(hold, 180) }
      end
      touch(udid, name, dir) if @xctestrun && @touch_devices.any? { |prefix| name.start_with?(prefix) }
    rescue => e
      puts "::error::#{name}: #{e.message}"
      @results["#{name} #{@orientation} error"] = { "ok" => false, "error" => e.message }
    ensure
      @mac.run(["xcrun", "simctl", "shutdown", udid], out: File::NULL, err: File::NULL)
      @mac.run(["xcrun", "simctl", "delete", udid], out: File::NULL, err: File::NULL)
    end
  end

  # Starts the UI test that turns the device and holds it turned, and
  # returns its process id once it has.
  private def turn(udid, name, dir)
    ready = File.join(dir, "hold-ready")
    env = { "KIT_ORIENTATION" => "landscape", "KIT_READY" => ready, "KIT_DONE" => File.join(dir, "hold-done") }
    hold = start_test(udid, "KitHold/testHold", dir, env)
    # The UI test on a runner's first Simulator has spent seven minutes
    # starting its runner app, which then ended without ever connecting
    # ("Early unexpected exit, operation never finished bootstrapping"),
    # while every later device's test turned it. So a test that never
    # turns the device is ended and started once more on the same
    # device, now warm, before the device fails.
    unless wait_for(ready, hold, 420)
      stop_test(hold)
      puts "  the UI test never turned the device (#{dir}/xcodebuild-testHold.log); starting it once more"
      hold = start_test(udid, "KitHold/testHold", dir, env, again: "-again")
      raise "#{name}: the UI test never turned the device, twice (#{dir}/xcodebuild-testHold-again.log)" unless wait_for(ready, hold, 420)
    end

    @mac.run(["xcrun", "simctl", "io", udid, "screenshot", File.join(dir, "turned.png")], out: File::NULL, err: File::NULL)
    hold
  end

  private def launches(udid, name, device_dir)
    pids = []
    @launches.each.with_index(1) do |(mode, env), attempt|
      seconds = (mode == :idle) ? [@seconds, IDLE_SECONDS].max : @seconds
      dir = File.join(device_dir, "run-#{attempt}-#{mode}")
      FileUtils.mkdir_p(dir)
      puts "  launch #{attempt} of #{@launches.size}: #{mode}, #{seconds} s"
      since = log_start
      pid = launch(udid, env)
      raise "launch #{attempt} reused process #{pid}" if pids.include?(pid)

      pids << pid
      started = @mac.now
      shots = shooter(udid, dir, shot_times(seconds))
      loop do
        @mac.pause 3
        exited = messages(udid, since, File.join(dir, "subsystem.ndjson")).any? { |_, category, text| ending(category, text) }
        break if (exited || @mac.now - started > seconds || !crashes(started).empty?) && @mac.done?(shots)
      end
      entries, alive = collect(udid, dir, since, started, pid)
      result = verdict(entries, alive, dir)
      lines = entries.select { |_, category, _| category == "ruby" }.map(&:last)
      result["expect_matched"] = (mode == :normal && @expect) ? !@expect.match(lines.join("\n")).nil? : nil
      result["ok"] = result["clean"] && result["expect_matched"] != false
      result["env"] = env.map { |key, value| "#{key}=#{value}" }.join(" ") if mode == :extra
      result["output"] = lines.first(60) if mode == :extra
      record("#{name} #{@orientation} ##{attempt} #{mode}", result)
    end
  end

  # Runs the UI test that taps and turns the device against one launch.
  private def touch(udid, name, device_dir)
    dir = File.join(device_dir, "touch")
    FileUtils.mkdir_p(dir)
    puts "  touch and rotation test"
    ready = File.join(dir, "touch-ready")
    test = start_test(udid, "TouchTest/testTouchAndRotation", dir,
      { "KIT_READY" => ready, "KIT_APP" => @identifier, "KIT_SHOTS" => dir })
    if wait_for(ready, test, 420)
      since = log_start
      started = @mac.now
      pid = launch(udid, @touch_env)
      passed = wait_test(test, 600)
      entries, alive = collect(udid, dir, since, started, pid)
      result = verdict(entries, alive, dir)
      result["test_passed"] = passed
      result["probe"] = entries.map(&:last).grep(/probe:|touch|resize/i).first(40)
      result["ok"] = passed && result["clean"]
    else
      result = { "ok" => false, "error" => "the touch test never became ready (#{dir}/xcodebuild-testTouchAndRotation.log)" }
    end
    record("#{name} touch", result)
  end

  private def record(title, result)
    @results[title] = result
    puts "  => #{result['ok'] ? 'ok' : 'FAILED'} #{result.dup.tap { |shown| shown.delete('ok') }.to_json}"
  end

  # The time to read a launch's log from, a little before it, in the form
  # log show takes.
  private def log_start
    (@mac.now - 2).strftime("%Y-%m-%d %H:%M:%S")
  end

  # The app's log entries since +since+, as [time, category, message].
  private def messages(udid, since, log)
    predicate = "subsystem == \"#{@identifier}\""
    command = %W[xcrun simctl spawn #{udid} log show --start #{since} --style ndjson --info --debug --predicate #{predicate}]
    @mac.run(command, out: log, err: File::NULL)
    File.readlines(log).map do |line|
      entry = JSON.parse(line)
      (entry.is_a?(Hash) && entry["eventMessage"]) ? [entry["timestamp"], entry["category"], entry["eventMessage"]] : nil
    rescue JSON::ParserError
      nil
    end.compact
  end

  private def shot_times(seconds)
    ([2, 5, 9, seconds / 2, seconds - 1].select { |time| time >= 1 && time < seconds }).uniq.sort
  end

  # Takes screenshots from a process of its own, on the wall clock since
  # launch, so a slow log query never delays one; each file names the
  # second it was taken at.
  private def shooter(udid, dir, times)
    script = times.each_cons(2).inject("sleep #{times.first}; shot #{times.first}") { |text, (a, b)| "#{text}; sleep #{b - a}; shot #{b}" }
    shot = "shot() { xcrun simctl io #{udid} screenshot \"#{dir}/simulator-$(printf %02d $1)s.png\" >/dev/null 2>&1; }"
    @mac.start(["/bin/sh", "-c", "#{shot}; #{script}"])
  end

  private def crashes(since)
    Dir.glob(File.join(Dir.home, "Library/Logs/DiagnosticReports/#{@executable}*")).select { |crash| File.mtime(crash) >= since - 5 }
  end

  private def launch(udid, env)
    child = env.to_h { |key, value| ["SIMCTL_CHILD_#{key}", value] }
    launched, status = @mac.try(child, "xcrun", "simctl", "launch", udid, @identifier)
    raise "simctl launch failed: #{launched}" unless status.success?

    pid = Integer(launched[/: (\d+)\s*\z/, 1])
    puts "  launched #{@identifier} as process #{pid}#{env.empty? ? ' with no settings' : " with #{env.map { |key, value| "#{key}=#{value}" }.join(' ')}"}"
    pid
  end

  # Ends a launch: terminates the app, and keeps its log, its process's
  # log, its data container, and its crash reports in +dir+. Returns the
  # app's log entries and whether the app was still running.
  private def collect(udid, dir, since, started, pid)
    alive = @mac.running?(pid)
    @mac.run(["xcrun", "simctl", "terminate", udid, @identifier], out: File::NULL, err: File::NULL)
    @mac.pause 3
    entries = messages(udid, since, File.join(dir, "subsystem.ndjson"))
    File.write(File.join(dir, "subsystem.log"), "#{entries.map { |time, category, text| "#{time} [#{category}] #{text}" }.join("\n")}\n")
    entries.each { |time, category, text| puts "    #{time[11, 12]} [#{category}] #{text}" }
    File.write(File.join(dir, "process.log"), @mac.output("xcrun", "simctl", "spawn", udid, "log", "show",
      "--start", since, "--style", "compact", "--info", "--predicate", "process == \"#{@executable}\""))
    data, = @mac.try({}, "xcrun", "simctl", "get_app_container", udid, @identifier, "data")
    FileUtils.cp_r(data.strip, File.join(dir, "data-container")) unless data.strip.empty?
    crashes(started).each { |crash| FileUtils.cp(crash, dir) }
    [entries, alive]
  end

  # The status a log entry says the game ended with, or nil: Lota's line when
  # the game quits and starts again (lib/lota/boot.rb), or the host's when
  # the Ruby program itself ends (ext/lota/phone/host/ios/Host/main.m).
  private def ending(category, text)
    case category
    when "ruby" then text[/\ALota: the game quit with status (-?\d+),/, 1]
    when "app" then text[/exited with status (-?\d+)/, 1]
    end
  end

  private def verdict(entries, alive, dir)
    exits = entries.map { |_, category, text| ending(category, text) }.compact
    bugs = entries.map(&:last).grep(/\[BUG\]/)
    crashed = !Dir.glob(File.join(dir, "*.ips")).empty?
    exit_status = exits.find { |status| status != "0" } || exits.last
    ended = exit_status ? (exit_status == "0") : alive
    {
      "exit" => exit_status,
      "running_at_end" => alive,
      "crash_report" => crashed,
      "bug_lines" => bugs,
      "ruby_lines" => entries.count { |_, category, _| category == "ruby" },
      "clean" => !crashed && bugs.empty? && ended,
    }
  end

  # Starts the UI test +test+ on +udid+; +again+ names a second attempt's
  # log and result bundle apart from the first's, which xcodebuild will not
  # write over.
  private def start_test(udid, test, dir, env, again: "")
    log = File.join(dir, "xcodebuild-#{test.split('/').last}#{again}.log")
    runner = env.to_h { |key, value| ["TEST_RUNNER_#{key}", value] }
    command = [
      runner,
      "xcodebuild",
      "test-without-building",
      "-xctestrun",
      @xctestrun,
      "-destination",
      "id=#{udid}",
      "-only-testing:#{@executable}UITests/#{test}",
      "-resultBundlePath",
      File.join(dir, "#{test.split('/').first}#{again}.xcresult"),
]
    @mac.start(command, out: log, err: [:child, :out])
  end

  # Ends the UI test +pid+ if it still runs.
  private def stop_test(pid)
    @mac.stop(pid) unless @mac.done?(pid)
  end

  # Waits up to +seconds+ for the UI test +pid+ to write +file+, and returns
  # whether it did.
  private def wait_for(file, pid, seconds)
    deadline = @mac.now + seconds
    until File.exist?(file)
      return false if @mac.done?(pid) || @mac.now > deadline

      @mac.pause 1
    end
    true
  end

  # Waits up to +seconds+ for the UI test +pid+ to end, ending it after that,
  # and returns whether it passed.
  private def wait_test(pid, seconds)
    deadline = @mac.now + seconds
    until @mac.done?(pid)
      if @mac.now > deadline
        @mac.stop(pid)
        return false
      end
      @mac.pause 2
    end
    @mac.succeeded?(pid)
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  exit KitSimulator.new(ARGV, ENV).call
end
