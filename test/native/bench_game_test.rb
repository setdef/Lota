# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require "json"
require "rbconfig"
require "tmpdir"

# rake bench's game for Lota (tasks/bench/lota), each scenario run with the
# lota program for a few frames of a few draws: what it calls, how often,
# and what it reports. rake test:parity runs both engines' games beside
# each other, and compares what they report (test/parity/bench_games_test.rb).
class BenchGameTest < Minitest::Test
  include NativeHelper

  # One frame warms up and two are timed. A frame's 101 draws reach the
  # second row of the grid.
  WARMUP = 1
  FRAMES = 2
  DRAWS = 101
  DRAWN = WARMUP + FRAMES

  # Runs the game for +scenario+, with +environment+ added, and returns its
  # report, what it called, its output, and its status.
  def run_scenario(scenario, environment = {}, report: nil)
    Dir.mktmpdir("lota-bench-game-") do |folder|
      path = report || File.join(folder, "report.json")
      log = File.join(folder, "calls.json")
      variables = {
        **TestHome.environment(folder),
        "LOTA_BENCH_SCENARIO" => scenario,
        "LOTA_BENCH_REPORT" => path,
        "LOTA_BENCH_DRAWS" => DRAWS.to_s,
        "LOTA_BENCH_WARMUP" => WARMUP.to_s,
        "LOTA_BENCH_FRAMES" => FRAMES.to_s,
        "LOTA_BENCH_CALLS" => "1000",
        "LOTA_BENCH_CALLS_LOG" => log,
      }
      output, status = game(variables.merge(environment))
      found = report ? Dir.glob("**/#{report}", File::FNM_DOTMATCH, base: folder).map { |name| File.join(folder, name) } : [path]
      written = (found.size == 1 && File.exist?(found.first)) ? JSON.parse(File.read(found.first)) : nil
      [written, File.exist?(log) ? JSON.parse(File.read(log)) : nil, output, status]
    end
  end

  def game(environment)
    native = File.dirname(File.dirname(loaded("lota/native")))
    load_path = [native, File.join(ROOT, "lib"), File.dirname(loaded("lota_native_test"))].uniq
    setup = ENV["BUNDLER_SETUP"] ? ["-r#{ENV['BUNDLER_SETUP']}"] : []
    capture2e(environment, RbConfig.ruby, "-I#{load_path.join(File::PATH_SEPARATOR)}", *setup,
      "-r#{File.expand_path('quit_on_error.rb', __dir__)}", "-r#{File.expand_path('bench_calls.rb', __dir__)}",
      File.join(ROOT, "exe/lota"), File.join(ROOT, "tasks/bench/lota"))
  end

  def loaded(feature)
    $LOADED_FEATURES.find { |path| path.sub(/\.\w+\z/, "").end_with?("/#{feature}") }
  end

  # Where the draw +index+ puts its rectangle.
  def place(index) = "#{(index % 100) * 8}, #{(index / 100) * 6}"

  # What the frames of a run call, when each draw makes the calls that the
  # block returns for its index.
  def drawn
    DRAWS.times.flat_map { |index| yield index }.tally.transform_values { |count| count * DRAWN }
  end

  def color(index) = "#{(index % 8) * 0.125}, #{(index % 4) * 0.25}, #{(index % 2) * 0.5}, 1.0"

  def native_rectangle(index) = "Native.rectangle(fill, #{place(index)}, 4, 4)"

  # Lota's public rectangle gives the binding its corners' radii and points
  # too, which a game that draws a plain rectangle leaves nil.
  def through_rectangle(at) = "Native.rectangle(fill, #{at}, 4, 4, , , )"

  def assert_scenario(name, expected)
    report, calls, output, status = run_scenario(name)

    assert_predicate status, :success?, output
    assert_equal expected, calls
    assert_equal ["lota", name, DRAWS, "wall", FRAMES, FRAMES],
      [*report.values_at("engine", "scenario", "draws", "gc_clock"), report["draw"].size, report["frame"].size], output
  end

  def test_ruby_noop_calls_a_ruby_method_in_place_of_the_engine
    assert_scenario "ruby_noop", { "nothing" => DRAWS * DRAWN }
  end

  def test_noop_crosses_into_cpp_that_does_nothing
    assert_scenario "noop", drawn { |i| ["Test.noop_rectangle(fill, #{place(i)}, 4, 4)"] }
  end

  def test_native_calls_the_binding
    assert_scenario "native", drawn { |i| [native_rectangle(i)] }
  end

  def test_rectangle_calls_what_a_game_calls
    assert_scenario "rectangle", drawn { |i| ["Graphics.rectangle(fill, #{place(i)}, 4, 4)", through_rectangle(place(i))] }
  end

  def test_set_color_sets_a_color_for_each_rectangle
    assert_scenario "set_color", drawn { |i| ["Native.set_color(#{color(i)})", native_rectangle(i)] }
  end

  def test_color_writer_sets_it_through_the_writer
    assert_scenario "color_writer",
      drawn { |i| ["Graphics.color=(#{color(i)})", "Native.set_color(#{color(i)})", native_rectangle(i)] }
  end

  def test_color_reader_reads_it_before_each_rectangle
    assert_scenario "color_reader", drawn { |i| ["Graphics.color()", native_rectangle(i)] }
  end

  def test_frame_makes_a_games_calls_for_each_thing
    assert_scenario "frame", drawn { |i|
      [
        "Graphics.push()",
        "Graphics.translate(#{place(i)})",
        "Graphics.color=(#{color(i)})",
        "Native.set_color(#{color(i)})",
        "Graphics.color()",
        "Graphics.rectangle(fill, 0, 0, 4, 4)",
        through_rectangle("0, 0"),
        "Graphics.print(hp, 0, 0)",
        "Graphics.pop()",
]
    }
  end

  CALLED = [
    "empty block",
    "Lota::Graphics.width",
    "Lota::Graphics.color",
    "Lota::Graphics.dimensions",
    "Lota::Native::Graphics.set_color(r, g, b, a)",
    "Lota::Graphics.color = r, g, b, a",
    "LotaNativeTest.noop_rectangle",
    "Lota::Native::Graphics.rectangle",
    "Lota::Graphics.rectangle",
].freeze

  # Six runs of each call's 1,000: the one that warms up, and five timed.
  def test_calls_times_each_single_call
    report, calls, output, status = run_scenario("calls")

    assert_predicate status, :success?, output
    assert_equal CALLED, report["calls"].keys, output
    assert(report["calls"].values.all? { |call| call["seconds"].positive? }, report.inspect)
    %w[Graphics.width() Graphics.dimensions() Test.noop_rectangle(fill,\ 8,\ 6,\ 4,\ 4)].each do |call|
      assert_equal 6_000, calls[call], call
    end
    assert_equal 6_000, calls["Graphics.rectangle(fill, 8, 6, 4, 4)"]
    assert_equal 6_000, calls["Native.rectangle(fill, 8, 6, 4, 4)"]
    assert_equal 6_000, calls[through_rectangle("8, 6")]
    assert_operator report.dig("calls", "Lota::Graphics.color", "allocations"), :>=, 1
  end

  # A phone's app has no test extension, so the game runs without it.
  def test_without_the_test_extension_the_collectors_time_is_rubys_and_noop_is_left_out
    report, calls, output, status = run_scenario("calls", { "LOTA_BENCH_NATIVE_TEST" => "0" })

    assert_predicate status, :success?, output
    assert_equal ["GC.total_time", CALLED - ["LotaNativeTest.noop_rectangle"]], [report["gc_clock"], report["calls"].keys]
    refute(calls.keys.any? { |call| call.start_with?("Test.") }, calls.keys.inspect)
  end

  def test_noop_without_the_test_extension_says_it_needs_it
    report, _calls, output, _status = run_scenario("noop", { "LOTA_BENCH_NATIVE_TEST" => "0" })

    assert_nil report
    assert_includes output, "the scenario noop needs lota_native_test"
  end

  def test_an_unknown_scenario_is_named
    report, _calls, output, status = run_scenario("blip")

    refute_predicate status, :success?, output
    assert_nil report
    assert_includes output, 'unknown scenario "blip"'
  end

  def test_the_report_names_the_jit_that_runs
    %w[yjit zjit].each do |jit|
      report, _calls, output, _status = run_scenario("ruby_noop", { "BENCH_TEST_JIT" => jit })

      assert_equal jit, report["jit"], output
    end
    report, _calls, output, _status = run_scenario("ruby_noop")

    assert_equal "interpreter", report["jit"], output
  end

  # A phone's game writes to its save directory, where the report's name is
  # no absolute path.
  def test_a_relative_report_is_written_in_the_save_directory
    report, _calls, output, status = run_scenario("ruby_noop", report: "report.json")

    assert_predicate status, :success?, output
    assert_equal "ruby_noop", report && report["scenario"], output
  end
end
