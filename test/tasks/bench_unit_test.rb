# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/bench"
require_relative "../../tasks/bench/recorder"
require "rake"
require "stringio"

# The parts of rake bench's code that start no process: its tasks, its
# report's tables, and how it describes the machine.
class BenchUnitTest < Minitest::Test
  include TreeHelper

  # What a runner measured, in place of running anything.
  Measured = Struct.new(:results) do
    def call(_scenarios) = results
  end

  def result(engine, jit, name, data = {})
    Bench::Result.new(Bench::Scenario.new(engine:, jit:, name:), { "draws" => 10, "ruby" => "ruby 4", **data })
  end

  def frames
    { "draw" => [0.008], "frame" => [0.010] }
  end

  def report(*results)
    Bench::Report.new(results, settings: Bench::Settings.from({}), machine: []).to_s
  end

  def test_publish_prints_what_it_writes
    in_tree do |dir|
      path = File.join(dir, "report.txt")
      out = StringIO.new
      runner = Measured.new([result("lota", "yjit", "rectangle", frames)])

      Bench.publish(runner, [], path:, out:, settings: Bench::Settings.from({}), machine: ["Machine: a test"])

      assert_includes out.string, "Machine: a test"
      assert_equal out.string, File.read(path)
    end
  end

  def test_single_calls_are_ranked_by_their_time_in_all
    calls = { "a" => { "seconds" => 1.0 }, "b" => { "seconds" => 2.0 } }

    assert_in_delta 3.0, result("lota", "yjit", "calls", "calls" => calls).rank
  end

  def test_a_games_run_is_ranked_by_its_update_and_draw
    run = result("lota", "yjit", "flash_blip", "update" => [1.0, 2.0, 9.0], "draw" => [1.0, 2.0, 9.0])

    assert_in_delta 4.0, run.rank
  end

  def test_the_report_leaves_loves_column_out_of_a_breakdown_with_no_love
    rows = %w[ruby_noop noop native rectangle].map { |name| result("lota", "yjit", name, frames) }

    assert_match(/^yjit( +\d+)+ +-$/, report(*rows))
  end

  def test_the_report_dashes_the_calls_a_jit_did_not_measure
    calls = { "color" => { "seconds" => 7e-7, "allocations" => 1.0 } }
    text = report(result("lota", "interpreter", "rectangle", frames), result("lota", "yjit", "calls", "calls" => calls))

    assert_match(/^color +- +- +700 +1\.00$/, text)
  end

  def test_the_report_dashes_the_collectors_columns_for_love
    assert_match(%r{^LÖVE set_color +luajit +8\.000 +- +- +- +- +- +10\.000/10\.000/10\.000$},
      report(result("love", "luajit", "set_color", frames.merge("lua" => "LuaJIT", "renderer" => "Metal"))))
  end

  def test_a_recorder_that_timed_no_frame_counted_no_collections
    assert_empty Bench::Recorder.new(warmup: 1, frames: 1).gc
  end

  # Ruby keeps only the latest collection's cause, so a major collection
  # that a minor one followed has none left to read.
  def test_the_recorder_counts_a_major_collection_it_saw_no_cause_of_as_unseen
    recorder = Bench::Recorder.new(warmup: 0, frames: 1)
    recorder.draw do
      GC.start
      GC.start(full_mark: false)
    end

    assert_operator recorder.major_causes.fetch("unseen"), :>=, 1
    refute_includes recorder.major_causes, "force"
    refute_includes recorder.major_causes, ""
  end

  # A machine that answers each command with its name's entry in +answers+,
  # and holds the files +files+.
  def machine(linux:, answers: {}, files: {})
    capture = -> (*command) { answers[command.join(" ")] }
    Bench::Machine.new(capture:, linux:, read: files.method(:fetch))
  end

  LINUX_FILES = {
    "/proc/meminfo" => "MemTotal:       16777216 kB\n",
    "/etc/os-release" => "NAME=Test\nPRETTY_NAME=\"Test Linux 1\"\n",
  }.freeze

  def test_a_linux_machine_is_described_by_lscpu_and_its_files
    lines = machine(linux: true, files: LINUX_FILES,
      answers: { "lscpu" => "Model name:   A Processor", "nproc" => "8", "uname -r" => "7.0" }).lines

    assert_equal ["Machine: A Processor, 8 processors, 16 GB", "System: Test Linux 1 (Linux 7.0)"], lines.first(2)
  end

  def test_a_linux_processor_that_lscpu_does_not_name_goes_by_its_architecture
    lines = machine(linux: true, files: LINUX_FILES, answers: { "lscpu" => "CPU(s): 8", "uname -m" => "aarch64" }).lines

    assert lines.first.start_with?("Machine: aarch64, ")
  end

  def test_a_mac_is_described_by_its_own_tools
    lines = machine(linux: false, answers: {
      "sysctl -n hw.model" => "Mac1,1",
      "sysctl -n machdep.cpu.brand_string" => "Apple M1",
      "sysctl -n hw.memsize" => (8 * (1024 ** 3)).to_s,
      "sw_vers -productVersion" => "27.0",
      "sw_vers -buildVersion" => "24A1",
      "pmset -g ps" => "Now drawing from 'AC Power'\n -InternalBattery-0",
    }).lines

    assert_equal ["Machine: Mac1,1, Apple M1, 8 GB", "System: macOS 27.0 (24A1)", "Power: 'AC Power'"], lines.first(3)
  end

  def test_the_machine_marks_a_commit_that_has_uncommitted_changes
    head = -> (dir) { "git -C #{dir} rev-parse --short HEAD" }
    changes = "git -C #{Bench::ROOT} status --porcelain --untracked-files=no"
    love = File.join(Bench::ROOT, "vendor/love")
    lines = machine(linux: false,
      answers: { head.(Bench::ROOT) => "abc", changes => " M lib/lota.rb", head.(love) => "def" }).lines

    assert_equal "Lota: abc with uncommitted changes; LÖVE: def", lines.last
  end

  # Runs the block with +object+'s method +name+ answered by +stand_in+.
  def replacing(object, name, stand_in)
    original = object.method(name)
    verbose = $VERBOSE
    $VERBOSE = nil
    object.define_singleton_method(name, stand_in)
    yield
  ensure
    object.define_singleton_method(name, original)
    $VERBOSE = verbose
  end

  # tasks/bench.rake's tasks, loaded once, since Ruby's Coverage counts only
  # a file's latest load.
  def self.tasks
    @tasks ||= Rake::Application.new.tap do |application|
      previous = Rake.application
      Rake.application = application
      load File.expand_path("../../tasks/bench.rake", __dir__)
      Rake.application = previous
    end
  end

  # The task +name+ of tasks/bench.rake, and the runner, scenarios, and
  # rest that it publishes, with +environment+ set and nothing measured.
  def run_task(name, environment, failure: nil)
    previous = Rake.application
    Rake.application = self.class.tasks
    task = Rake.application[name]
    published = nil
    publish = lambda do |runner, scenarios, **report|
      raise Bench::Failure, failure if failure

      published = { runner:, scenarios:, **report }
    end
    with_environment(environment) do
      replacing(Bench, :publish, publish) do
        replacing(Bench::Machine, :capture, -> (*) { "x" }) { task.execute }
      end
    end
    [task, published]
  ensure
    Rake.application = previous
  end

  def with_environment(environment)
    previous = ENV.to_h
    ENV.delete_if { |key, _| key.start_with?("BENCH_") }
    ENV.update(environment)
    yield
  ensure
    ENV.replace(previous)
  end

  def test_rake_bench_builds_lota_and_love_and_publishes_the_scenarios_asked_for
    task, published = run_task("bench", { "BENCH_SCENARIOS" => "calls", "LOTA_REFERENCE_LOVE" => "/love" })

    assert_equal %w[compile reference:love], task.prerequisites
    assert_instance_of Bench::Runner, published.fetch(:runner)
    assert_equal Bench::Scenario.from("BENCH_SCENARIOS" => "calls"), published.fetch(:scenarios)
    assert_equal File.expand_path("tmp/bench/report.txt"), published.fetch(:path)
    assert_equal Bench::Settings.from({}), published.fetch(:settings)
    refute_empty published.fetch(:machine)
  end

  def test_rake_bench_ends_with_the_message_of_a_failure
    _, err = capture_io do
      assert_raises(SystemExit) { run_task("bench", { "LOTA_REFERENCE_LOVE" => "/love" }, failure: "it broke") }
    end

    assert_equal "❌ it broke\n", err
  end

  def phone(environment, failure: nil)
    described = -> (commits) { ["Device: a test", commits] }
    replacing_instances(Bench::Device, :lines, described) do
      run_task("bench:ios",
        { "BENCH_IOS_DEVICE" => "phone", "BENCH_IOS_APP" => "com.example.Bench", **environment }, failure:)
    end
  end

  # Runs the block with each +klass+'s method +name+ answered by +stand_in+.
  def replacing_instances(klass, name, stand_in)
    original = klass.instance_method(name)
    verbose = $VERBOSE
    $VERBOSE = nil
    klass.define_method(name, &stand_in)
    yield
  ensure
    klass.define_method(name, original)
    $VERBOSE = verbose
  end

  def test_rake_bench_ios_runs_lota_alone_when_no_love_app_is_named
    _, published = phone({})

    assert_equal %w[lota], published.fetch(:scenarios).map(&:engine).uniq
    assert_instance_of Bench::Device, published.fetch(:runner)
    assert_equal ["Device: a test"], published.fetch(:machine).first(1)
    assert_equal File.expand_path("tmp/bench/ios/report.txt"), published.fetch(:path)
  end

  def test_rake_bench_ios_runs_love_too_when_its_app_is_named
    _, published = phone({ "BENCH_IOS_LOVE_APP" => "com.example.Love" })

    assert_equal %w[lota love], published.fetch(:scenarios).map(&:engine).uniq
    assert_equal({
      "lota" => Bench::Device::App.new(identifier: "com.example.Bench", save: "Library/Application Support/lota"),
      "love" => Bench::Device::App.new(identifier: "com.example.Love", save: "Library/Application Support/bench"),
    }, published.fetch(:runner).instance_variable_get(:@apps))
  end

  def test_rake_bench_ios_takes_each_apps_save_directory_from_the_environment
    _, published = phone({ "BENCH_IOS_LOVE_APP" => "l", "BENCH_IOS_SAVE" => "a", "BENCH_IOS_LOVE_SAVE" => "b" })

    assert_equal %w[a b], published.fetch(:runner).instance_variable_get(:@apps).values.map(&:save)
  end

  def test_rake_bench_ios_asks_for_the_device_and_lotas_app
    {
      {} => "❌ Set BENCH_IOS_DEVICE to the device's name or identifier\n",
      { "BENCH_IOS_DEVICE" => "phone" } => "❌ Set BENCH_IOS_APP to the bench game's bundle identifier\n",
    }.each do |environment, message|
      _, err = capture_io { assert_raises(SystemExit) { run_task("bench:ios", environment) } }

      assert_equal message, err
    end
  end

  def test_rake_bench_ios_ends_with_the_message_of_a_failure
    _, err = capture_io { assert_raises(SystemExit) { phone({}, failure: "no phone") } }

    assert_equal "❌ no phone\n", err
  end
end
