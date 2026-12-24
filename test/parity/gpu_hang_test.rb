# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "parity_helper"

# What the parity harness makes of a GPU that hangs, as the GPU of a CI
# runner does now and then: a hang under either engine runs the game again,
# one that repeats under Lota alone fails the test, and one that repeats
# under the reference love too is the computer's fault. Stand-ins for the
# two engines print what the Metal watch prints for a hang, so the tests
# need no GPU, and run where there is no Metal too.
class GpuHangTest < Minitest::Test
  HANG = "lota-metal-watch: a committed command buffer ended with status 5 (error), error: " \
    "Error Domain=MTLCommandBufferErrorDomain Code=2 \"Caused GPU Hang Error (00000003:kIOGPUCommandBufferCallbackErrorHang)\""

  # A stand-in for an engine: it takes a line off the file +script+ each time
  # it runs, prints HANG when that says to hang, and writes the report the
  # probe writes, naming its run.
  ENGINE = <<~RUBY
    #!#{RbConfig.ruby} --disable-gems
    plan = __FILE__ + ".plan"
    turn, *rest = File.readlines(plan, chomp: true)
    File.write(plan, rest.join("\\n"))
    File.write(__FILE__ + ".runs", "x", mode: "a")
    puts #{HANG.dump} if turn == "hang"
    puts "drew"
    File.write(ENV["LOTA_PARITY_REPORT"], '{"compared": 3}') if ENV["LOTA_PARITY_REPORT"] && turn != "hang"
    File.write(File.join(ENV.fetch("HOME"), "saved"), turn.to_s)
  RUBY

  SCRIPT = Parity::Script.new(frames: 3, fps: 60, holds: [])

  def setup
    @dir = Dir.mktmpdir("lota-gpu-hang-")
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  # A stand-in that hangs or draws in each of its +turns+, and draws after.
  def engine(name, *turns)
    path = File.join(@dir, name)
    File.write(path, ENGINE)
    File.write("#{path}.plan", turns.join("\n"))
    File.chmod(0o755, path)
    path
  end

  def runs(path) = File.exist?("#{path}.runs") ? File.size("#{path}.runs") : 0

  # A GitHub Actions step's files, in the test's folder, in place of those of
  # the step that runs the test, which a stand-in's hang must not write to.
  def step
    { "GITHUB_OUTPUT" => File.join(@dir, "output"), "GITHUB_STEP_SUMMARY" => File.join(@dir, "summary") }
  end

  def told(name) = File.exist?(step.fetch(name)) ? File.read(step.fetch(name), encoding: "UTF-8") : ""

  def love_run(path, step: self.step)
    Parity::LoveRun.new("game", SCRIPT, Dir.mktmpdir("love", @dir), love: path, cache: nil, step:)
  end

  def lota_run(path, love)
    run = nil
    _, @warned = capture_io { run = Parity::LotaRun.new("game", SCRIPT, love, @dir, command: [path]) }
    run
  end

  def test_a_run_the_gpu_drew_runs_once
    lota = engine("lota", "draw")
    run = lota_run(lota, love_run(engine("love")))

    assert_equal "drew\n", run.output.text
    assert_equal 1, runs(lota)
    assert_empty @warned
  end

  def test_lota_runs_again_from_nothing_after_the_gpu_hung_and_says_so
    lota = engine("lota", "hang", "draw")
    run = lota_run(lota, love_run(love = engine("love")))

    refute_predicate run.output, :gpu_hung?
    assert_equal 3, run.compared
    assert_equal ["saved"], Dir.children(run.home)
    assert_equal "draw", File.read(File.join(run.home, "saved"))
    assert_equal [2, 1], [runs(lota), runs(love)]
    assert_includes @warned, "kIOGPUCommandBufferCallbackErrorHang"
  end

  def test_a_hang_that_repeats_under_lota_alone_is_lotas
    lota = engine("lota", "hang", "hang")
    run = lota_run(lota, love_run(engine("love")))

    assert_predicate run.output, :gpu_hung?
    assert_equal 0, run.compared
    assert_equal 2, runs(lota)
    assert_empty told("GITHUB_OUTPUT")
  end

  def test_a_hang_that_repeats_under_both_engines_skips_the_test
    run = lota_run(engine("lota", "hang", "hang"), love_run(engine("love", "draw", "hang", "hang")))
    error = assert_raises(Minitest::Skip) { run.output }

    assert_equal Parity::GPU_BROKEN, error.message
    assert_equal "uncompared=true\n", told("GITHUB_OUTPUT")
    assert_equal "- `game` was not compared with LÖVE: #{Parity::GPU_BROKEN}\n", told("GITHUB_STEP_SUMMARY")
  end

  # Each test of a game's class asks for the same run.
  def test_the_summary_names_a_game_once_however_many_tests_skip
    love = love_run(engine("love", "hang", "hang"))
    2.times { assert_raises(Minitest::Skip) { love.output } }

    assert_equal 1, told("GITHUB_STEP_SUMMARY").lines.size
  end

  def test_a_skip_outside_github_actions_writes_nothing
    love = love_run(engine("love", "hang", "hang"), step: {})

    assert_raises(Minitest::Skip) { love.output }
    assert_empty Dir[File.join(@dir, "{output,summary}")]
  end

  # LÖVE runs again after one hang of its own, so two hangs, with no Lota
  # drawing, leave nothing to compare Lota with, and Lota doesn't run.
  def test_a_reference_the_gpu_hung_in_twice_skips_the_test_before_lota_runs
    love = love_run(engine("love", "hang", "hang"))
    lota = engine("lota")

    assert_raises(Minitest::Skip) { love.output }
    assert_raises(Minitest::Skip) { lota_run(lota, love) }
    assert_equal 0, runs(lota)
    assert_equal "uncompared=true\n", told("GITHUB_OUTPUT").lines.uniq.join
  end

  def test_a_reference_the_gpu_hung_in_once_is_the_second_run
    love = love_run(path = engine("love", "hang", "draw"))

    assert_equal "drew\n", love.output.text
    assert_equal 2, runs(path)
  end

  # Metal refuses a command buffer for a fault in what the program sent it,
  # too, and that is never the computer's.
  def test_a_command_buffer_that_failed_without_a_hang_does_not_run_lota_again
    output = Parity.output("lota-metal-watch: a committed command buffer ended with status 5 (error), error: Page Fault\n", nil)
    ran = 0

    assert_equal [output, false], Parity.past_hang(-> { flunk }) { (ran += 1) && output }
    assert_equal 1, ran
  end
end
