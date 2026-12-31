# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../ipad/simulator"
require "json"

# What the iOS kit's workflow makes of its Simulator runs
# (ipad/simulator.rb). A stand-in answers for the Mac, so these tests show
# what the run does with each answer, and not that simctl or xcodebuild
# gives it.
class IosKitSimulatorTest < Minitest::Test
  include TreeHelper

  # A Mac whose apps log +log+ on each launch, whose clock moves only as
  # the run waits, and whose UI tests answer as told.
  class Mac
    Status = Struct.new(:success?)

    attr_reader :commands, :launched
    attr_accessor :log, :alive, :types, :runtimes, :ready, :passes, :launch_fails, :ends_after, :container, :reused_pid, :screenshots_end

    def initialize
      @commands = []
      @launched = []
      @log = []
      @alive = true
      @types = [type("iPhone 17 Pro", "iPhone"), type("iPad mini", "iPad")]
      @runtimes = [runtime("27.0")]
      @ready = -> (_attempt) { true }
      @passes = true
      @clock = Time.now
      @pid = 100
      @tests = 0
      @screenshots_end = true
    end

    def type(name, family) = { "name" => name, "identifier" => "id.#{name}", "productFamily" => family }

    def runtime(version, platform: "iOS", available: true)
      {
"name" => "iOS #{version}",
"identifier" => "runtime-#{version}",
"version" => version,
"platform" => platform,
"isAvailable" => available,
"supportedDeviceTypes" => nil,
}
    end

    def capture(*command)
      @commands << command
      return JSON.generate("runtimes" => runtimes.map { |each| each.merge("supportedDeviceTypes" => types) }) if command.include?("runtimes")

      "UDID\n"
    end

    def try(env, *command)
      @commands << command
      return ["#{container}\n", Status.new(true)] if command.include?("get_app_container")

      @launched << env
      pid = reused_pid || (@pid += 1)
      launch_fails ? ["no such app", Status.new(false)] : ["app: #{pid}\n", Status.new(true)]
    end

    def output(*command)
      @commands << command
      "the process's log"
    end

    def run(command, options = {})
      @commands << command
      File.write(options[:out], log.map { |line| "#{line}\n" }.join) if command.include?("ndjson")
      true
    end

    def start(command, _options = {})
      @commands << command
      pid = (@pid += 1)
      if command.include?("xcodebuild")
        env = command.first
        @tests += 1
        File.write(env.fetch("TEST_RUNNER_KIT_READY"), "") if ready.call(@tests)
        (@test_pids ||= []) << pid
      end
      pid
    end

    def running?(_pid) = alive

    # A screenshot process ends at once; a UI test once it has been waited
    # for +ends_after+ times, and never when that is nil.
    def done?(pid)
      return screenshots_end unless @test_pids&.include?(pid)

      @waits ||= Hash.new(0)
      return false if ends_after.nil?

      (@waits[pid] += 1) > ends_after
    end

    def succeeded?(_pid) = passes
    def stop(pid) = @commands << ["stop", pid]
    def now = @clock

    def pause(seconds)
      @clock += seconds
      @screenshots_end = true if @clock - Time.now > 60
    end
  end

  def setup
    @root = File.realpath(Dir.mktmpdir("lota-simulator"))
    @home = ENV.to_h.slice("HOME")
    ENV["HOME"] = @root
    @mac = Mac.new
    @out = File.join(@root, "out")
  end

  def teardown
    ENV.delete("HOME")
    ENV.update(@home)
    FileUtils.rm_rf(@root)
  end

  def entry(category, text) = JSON.generate("timestamp" => "2026-01-01 10:00:00.123456", "category" => category, "eventMessage" => text)

  def simulate(env = {}, orientation: "portrait", devices: ["iPhone 17 Pro"])
    arguments = ["/kit/Game.app", "com.example.Game", "Game", @out, orientation, *devices]
    passed = nil
    @output, = capture_io { passed = KitSimulator.new(arguments, env, mac: @mac).call }
    passed
  end

  def results(orientation = "portrait") = JSON.parse(File.read(File.join(@out, "results-#{orientation}.json")))

  def launch_of(number, mode = "normal") = results.fetch("iPhone 17 Pro portrait ##{number} #{mode}")

  def test_a_game_that_runs_on_passes_every_launch
    @mac.log = [entry("ruby", "hello")]

    assert simulate

    assert_equal ["iPhone 17 Pro portrait #1 normal", "iPhone 17 Pro portrait #2 normal", "iPhone 17 Pro portrait #3 idle"], results.keys
    assert_equal [true, true, 1], launch_of(1).values_at("ok", "running_at_end", "ruby_lines")
    log = File.read(File.join(@out, "iPhone-17-Pro-portrait/run-1-normal/subsystem.log"))
    assert_equal "2026-01-01 10:00:00.123456 [ruby] hello\n", log
    assert_equal "the process's log", File.read(File.join(@out, "iPhone-17-Pro-portrait/run-1-normal/process.log"))
    assert_includes @output, "    10:00:00.123 [ruby] hello\n"
  end

  def test_the_device_is_new_and_deleted_after_its_launches
    simulate

    simctl = @mac.commands.select { |command| command[0, 2] == %w[xcrun simctl] }.map { |command| command[2] }
    assert_equal %w[list create bootstatus install], simctl.first(4)
    assert_equal %w[shutdown delete], simctl.last(2)
  end

  def test_the_smoke_settings_go_to_normal_launches_and_none_to_the_idle_one
    simulate({ "KIT_SMOKE_ENV" => "A=1  B=two=2" })

    settings = { "SIMCTL_CHILD_A" => "1", "SIMCTL_CHILD_B" => "two=2" }
    assert_equal [settings, settings, {}], @mac.launched
  end

  def test_an_extra_launch_has_settings_of_its_own_and_its_output_is_kept
    @mac.log = [entry("ruby", "replayed")]

    simulate({ "KIT_SMOKE_ENV" => "A=1", "KIT_EXTRA_LAUNCHES" => "R=1 ; " })

    assert_equal({ "SIMCTL_CHILD_R" => "1" }, @mac.launched.last)
    assert_equal ["R=1", ["replayed"]], launch_of(4, "extra").values_at("env", "output")
  end

  def test_a_setting_that_is_no_pair_stops_the_run
    {
"A" => %("A" is not NAME=VALUE),
"1=2" => %("1=2" is not NAME=VALUE),
"OS_ACTIVITY_DT_MODE=1" => "freezes the app's log",
}.each do |text, why|
      _, errors = capture_io { assert_raises(SystemExit) { KitSimulator.new(%w[a i e o portrait], { "KIT_SMOKE_ENV" => text }) } }

      assert_includes errors, why, text
    end
  end

  def test_a_command_line_of_another_shape_stops_the_run
    _, errors = capture_io { assert_raises(SystemExit) { KitSimulator.new(%w[a i e o sideways], {}) } }
    assert_includes errors, "usage: simulator.rb"

    _, errors = capture_io { assert_raises(SystemExit) { KitSimulator.new(%w[a i e o landscape], {}) } }
    assert_includes errors, "landscape needs KIT_XCTESTRUN"
  end

  def test_a_game_that_quits_passes_only_with_status_0
    {
"Lota: the game quit with status 0, and starts again" => true,
"Lota: the game quit with status 2, and starts again" => false,
}.each do |line, passes|
      @mac.log = [entry("ruby", line)]
      @mac.alive = false

      assert_equal passes, simulate, line
    end
  end

  def test_a_program_that_ends_passes_only_with_status_0
    @mac.alive = false
    @mac.log = [entry("app", "Game exited with status 0"), entry("app", "Game exited with status 1")]

    refute simulate
    assert_equal "1", launch_of(1).fetch("exit")
  end

  def test_only_the_games_and_the_hosts_lines_say_how_it_ended
    @mac.log = [entry("other", "exited with status 1")]

    assert simulate
    assert_nil launch_of(1).fetch("exit")
  end

  def test_an_app_that_stops_without_saying_why_fails
    @mac.alive = false

    refute simulate
  end

  def test_rubys_report_of_a_crash_in_itself_fails_the_launch
    @mac.log = [entry("ruby", "boot.rb: [BUG] Segmentation fault")]

    refute simulate
    assert_equal ["boot.rb: [BUG] Segmentation fault"], launch_of(1).fetch("bug_lines")
  end

  def test_a_crash_report_of_the_apps_fails_the_launch_and_is_kept
    reports = File.join(@root, "Library/Logs/DiagnosticReports")
    write(reports, "Game-1.ips", "crash")
    write(reports, "Other-1.ips", "crash")
    old = write(reports, "Game-0.ips", "crash")
    File.utime(Time.now - 3600, Time.now - 3600, old)

    refute simulate

    assert_equal true, launch_of(1).fetch("crash_report")
    assert_equal ["Game-1.ips"], Dir.glob("*.ips", base: File.join(@out, "iPhone-17-Pro-portrait/run-1-normal"))
  end

  def test_what_the_log_says_besides_entries_is_passed_over
    @mac.log = ["Filtering the log data", "[1]", JSON.generate("count" => 1), entry("ruby", "kept")]

    simulate

    assert_equal 1, launch_of(1).fetch("ruby_lines")
  end

  def test_only_a_normal_launch_must_print_what_the_developer_expects
    @mac.log = [entry("ruby", "score 7")]

    assert simulate({ "KIT_SMOKE_EXPECT" => "score \\d" })
    assert_equal [true, nil], [launch_of(1).fetch("expect_matched"), launch_of(3, "idle").fetch("expect_matched")]

    refute simulate({ "KIT_SMOKE_EXPECT" => "level" })
    assert_equal [false, false, true], [launch_of(1).values_at("expect_matched", "ok"), launch_of(3, "idle").fetch("ok")].flatten
  end

  def test_the_apps_data_is_kept
    @mac.container = File.join(@root, "container")
    write(@mac.container, "save.txt", "saved")

    simulate

    assert_equal "saved", File.read(File.join(@out, "iPhone-17-Pro-portrait/run-1-normal/data-container/save.txt"))
  end

  # The screenshots are taken at these seconds since the launch.
  def test_screenshots_are_taken_while_the_launch_runs
    simulate({ "KIT_SMOKE_SECONDS" => "40" })

    script = @mac.commands.find { |command| command.first == "/bin/sh" }.last
    assert_equal %w[2 5 9 20 39], script.scan(/; shot (\d+)/).flatten
    assert_includes script, "sleep 2; shot 2; sleep 3; shot 5"
  end

  def test_a_launch_whose_time_is_up_is_read_once_its_screenshots_are_taken
    @mac.screenshots_end = false

    assert simulate({ "KIT_SMOKE_SECONDS" => "10" })
  end

  def test_an_app_that_cannot_be_launched_fails_its_device
    @mac.launch_fails = true

    refute simulate

    assert_equal "simctl launch failed: no such app", results.fetch("iPhone 17 Pro portrait error").fetch("error")
    assert_includes @output, "::error::iPhone 17 Pro: simctl launch failed"
  end

  # A process id seen before would be the earlier launch's app still running.
  def test_a_launch_that_answers_with_an_earlier_process_fails_its_device
    @mac.reused_pid = 7

    refute simulate

    assert_includes results.fetch("iPhone 17 Pro portrait error").fetch("error"), "launch 2 reused process 7"
  end

  def test_each_device_is_the_first_name_the_runtime_has
    simulate(devices: ["iPhone 99|iPad mini", "?iPhone 98|iPhone 97", "iPhone 17 Pro"])

    assert_equal ["iPad mini", "iPhone 17 Pro"], results.keys.map { |key| key[/\A(.*) portrait/, 1] }.uniq
    assert_includes @output, "no iPhone 98 or iPhone 97 on this runtime; skipped"
    assert_includes @output, "iPad types on iOS 27.0: iPad mini"
  end

  def test_a_device_the_runtime_lacks_stops_the_run
    error = assert_raises(RuntimeError) { simulate(devices: ["iPhone 99"]) }

    assert_equal "the runtime has none of iPhone 99", error.message
  end

  def test_the_newest_available_ios_runtime_is_used
    @mac.runtimes = [
      @mac.runtime("9.0"),
      @mac.runtime("26.1"),
      @mac.runtime("30.0", available: false),
      @mac.runtime("31.0", platform: "tvOS"),
]

    simulate

    assert_includes @output, "== runtime iOS 26.1 (runtime-26.1), portrait"
  end

  def test_a_mac_with_no_ios_runtime_stops_the_run
    @mac.runtimes = []

    error = assert_raises(RuntimeError) { simulate }

    assert_equal "no iOS Simulator runtime", error.message
  end

  def test_a_run_that_ran_nothing_fails
    refute simulate(devices: [])
  end

  LANDSCAPE = { "KIT_XCTESTRUN" => "/kit/Game.xctestrun" }.freeze

  def test_in_landscape_a_ui_test_holds_the_device_turned_while_the_launches_run
    @mac.ends_after = 0

    assert simulate(LANDSCAPE, orientation: "landscape")

    assert_equal({ "ok" => true }, results("landscape").fetch("iPhone 17 Pro landscape hold"))
    test = @mac.commands.find { |command| command.include?("xcodebuild") }
    assert_equal "landscape", test.first.fetch("TEST_RUNNER_KIT_ORIENTATION")
    assert_includes test, "-only-testing:GameUITests/KitHold/testHold"
    assert_path_exists File.join(@out, "iPhone-17-Pro-landscape/hold-done")
  end

  def test_a_ui_test_that_never_turns_the_device_is_started_once_more
    @mac.ready = -> (attempt) { attempt == 2 }
    @mac.ends_after = 1000

    refute simulate(LANDSCAPE, orientation: "landscape"), "the held test never ends, and fails"

    assert_includes @output, "starting it once more"
    assert_equal 2, @mac.commands.count { |command| command.first == "stop" }
    assert_equal false, results("landscape").fetch("iPhone 17 Pro landscape hold").fetch("ok")
  end

  def test_a_ui_test_that_never_turns_the_device_twice_fails_the_device
    @mac.ready = -> (_) { false }
    @mac.ends_after = 0

    refute simulate(LANDSCAPE, orientation: "landscape")

    assert_includes results("landscape").fetch("iPhone 17 Pro landscape error").fetch("error"), "never turned the device, twice"
    assert_empty @mac.launched
  end

  TOUCH = LANDSCAPE.merge("KIT_TOUCH_DEVICES" => "iPad, iPhone 17", "KIT_SMOKE_ENV" => "A=1", "KIT_TOUCH_ENV" => "B=2").freeze

  def test_a_touch_device_is_tapped_and_turned_and_keeps_what_the_game_logged
    @mac.log = [entry("ruby", "probe: tap at 1, 2"), entry("ruby", "other")]
    @mac.ends_after = 0

    assert simulate(TOUCH)

    assert_equal [true, ["probe: tap at 1, 2"]], results.fetch("iPhone 17 Pro touch").values_at("test_passed", "probe")
    assert_equal({ "SIMCTL_CHILD_A" => "1", "SIMCTL_CHILD_B" => "2" }, @mac.launched.last)
  end

  def test_a_touch_test_that_fails_fails_the_device
    @mac.ends_after = 0
    @mac.passes = false

    refute simulate(TOUCH)
    assert_equal false, results.fetch("iPhone 17 Pro touch").fetch("ok")
  end

  def test_a_touch_test_that_never_becomes_ready_fails_the_device
    @mac.ready = -> (_) { false }

    refute simulate(TOUCH)

    assert_includes results.fetch("iPhone 17 Pro touch").fetch("error"), "never became ready"
    assert_equal 3, @mac.launched.size
  end

  def test_another_device_is_not_tapped
    simulate(TOUCH.merge("KIT_TOUCH_DEVICES" => "iPad"))

    refute results.key?("iPhone 17 Pro touch")
  end
end
