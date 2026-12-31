# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "at_once"
require_relative "push_check"
require_relative "test_files"
require_relative "test_suites"

# Clear the default test task created by Minitest::TestTask if it exists
Rake::Task["test"].clear if Rake::Task.task_defined?("test")

# The quick gate (rake quick_gate, tasks/gate.rake) runs every test of
# test:ruby and test:parity but those QUICK_LEAVES_OUT names, as
# "Class" for all of a class's tests or "Class#test" for one, less those
# QUICK_KEEPS names, which stay as a smoke test of a class left out. What
# it leaves out is what took more than about a second and a half in the
# gate (doc/contributors/development.md, "Before every push"):
# processes that run a whole game, the parity games, the generator's
# second and third runs over all of LÖVE (the first, which every
# generator test shares, it keeps, in a lane of its own), and the
# sanitized suite, which it runs a part of. The committed bindings are
# checked before anything builds anyway (bindings:check).
QUICK_LEAVES_OUT = %w[
  SanitizedSuiteTest#test_the_native_suite_passes_under_the_sanitizers
  LotaRunTest
  CloseModulesTest
  InProcessRestartTest
  NoGameRunTest
  PhysicsBindingsTest#test_bodies_never_returns_a_wrapper_the_collector_found_dead
  Lota::JoystickEventsTest#test_joysticks_never_returns_a_wrapper_the_collector_found_dead
  NativeGemTest#test_a_warning_stops_the_build
  NativeGemTest#test_a_source_archive_that_is_missing_or_not_the_one_recorded_stops_the_build
  NativeGemTest#test_a_bundled_library_the_record_lacks_stops_the_build
  LicensingBundleTest
  HungProcessTest
  GeneratorTest#test_the_drift_gate_reports_edited_missing_and_stale_files
  GeneratorTest#test_the_committed_bindings_match_the_generator
  ArkanoidTest
  GravityWarsTest
  KleleAtomsTest
  FlashBlipMenusTest
  FlashBlipTest
  BenchGamesTest
  ReferenceCacheTest#test_a_cached_run_of_the_reference_love_is_what_running_it_again_gives
  DirectoryTest
  RunTest#test_a_slow_run_that_keeps_showing_frames_runs_to_its_end
] + [
  # NativeGemTest checks how the bundle finds what the gem carries as each
  # platform links it, libraries on Linux and frameworks on macOS, and
  # defines only the check for the platform it runs on.
  "NativeGemTest#test_the_bundle_loads_its_#{RUBY_PLATFORM.include?('linux') ? 'libraries' : 'frameworks'}_from_inside_the_gem",
].freeze
QUICK_KEEPS = %w[
  LotaRunTest#test_callbacks_run_in_loves_order_and_the_game_exits_with_its_status
  LotaRunTest#test_an_error_in_a_callback_shows_the_error_screen_and_prints_a_backtrace
  LotaRunTest#test_a_game_plays_from_a_lota_as_love_plays_a_love
  InProcessRestartTest#test_a_restart_runs_the_game_again_in_the_same_process_and_hands_over_its_value
  InProcessRestartTest#test_each_run_finds_the_engine_and_the_games_definitions_fresh
  NoGameRunTest#test_a_folder_dropped_on_the_screen_starts_as_the_game
  ArkanoidTest#test_1_01_theballthebricktheplatform_matches_love_frame_by_frame
].freeze

# Minitest's --exclude pattern for the tests the quick gate leaves out.
QUICK_EXCLUDE = begin
  names = -> (list) { list.map { |name| Regexp.escape(name) + (name.include?("#") ? "" : "#.*") }.join("|") }
  "/\\A(?!(?:#{names.call(QUICK_KEEPS)})\\z)(?:#{names.call(QUICK_LEAVES_OUT)})\\z/"
end

# The part of the sanitized suite the quick gate runs: the deliberate
# memory bugs, which show the sanitizers are on, the tests of how wrappers
# hold and release the engine's objects, and Lövetest's graphics tests,
# which reach most of the renderer.
QUICK_SANITIZED = %w[
  test/sanitizers/sanitizer_test.rb
  test/native/memory_test.rb
  test/native/release_queue_test.rb
  test/native/engine_object_test.rb
  test/lovetest/graphics_test.rb
].freeze

# What rake test:at_once and the smoke tier run in several processes at once
# (tasks/at_once.rb).
def at_once = AtOnce.new(suite: TEST_SUITES.fetch(:ruby), units: UNIT_TESTS, harness_units: PARITY_UNITS)

# test:ruby includes a test that runs test:native (test/tasks/sanitized_suite_test.rb),
# so rake test runs both.
desc "Run all tests, test:native among them"
task test: %w[test:ruby]

namespace :test do
  TestFiles::Task.create(:unit) do |t|
    t.test_globs = UNIT_TESTS
    t.test_prelude = UNIT_PRELUDE
  end
  Rake::Task["test:unit"].clear_comments.comment = "Run the unit tests, which build nothing and take seconds"

  desc "Run the tests but the unit tests, in several processes at once"
  task at_once: %w[compile test:at_once:built]

  namespace :at_once do
    # The same, for a caller that has built what they load.
    task(:built) { at_once.run(at_once.files, name: "test:at_once") }
  end

  namespace :smoke do
    # The smoke tier's tests but the unit tests, for rake push_check, which
    # has built what they load.
    task(:built, [:range]) do |_task, args|
      at_once.run(at_once.smoke_files(PushCheck.changes(Dir.pwd, args.fetch(:range))), name: "test:smoke")
    end
  end

  TestFiles::Task.create(:ruby) do |t|
    t.test_globs = TEST_SUITES.fetch(:ruby)
  end
  task ruby: :compile

  namespace :shard do
    RUBY_SHARDS.each do |name, globs|
      TestFiles::Task.create(name) do |t|
        t.test_globs = globs
        t.test_prelude = UNIT_PRELUDE if name == :unit
      end
      task name => :compile unless name == :unit
    end

    PARITY_SHARDS.each do |name, globs|
      TestFiles::Task.create(name) do |t|
        t.test_globs = globs
        # The harness can't run everywhere that rake test does, so nothing
        # may count on what it covers.
        t.unrecorded = true
      end
      task name => %w[compile reference:love]
    end
  end

  TestFiles::Task.create(:parity) do |t|
    t.test_globs = TEST_SUITES.fetch(:parity)
  end
  desc "Run each fixture game in the reference love and in Lota, and compare them frame by frame"
  task parity: %w[compile reference:love]

  desc "Run the native tests against Lota::Native built with ASan and UBSan"
  task native: %w[compile compile:sanitized] do
    command = SANITIZED.command(TestFiles.of(TEST_SUITES.fetch(:native)), load_path: %w[lib test])
    sh(*command) { |passed, status| TestFiles.check(passed, status, command) }
  end

  # The quick gate's tests, in the gate's shards: the native tests and
  # Lövetest, the tasks' tests, the generator's, the parity harness, and a
  # part of the sanitized suite.
  namespace :quick do
    {
      native: [RUBY_SHARDS.fetch(:native), %w[compile]],
      tasks: [RUBY_SHARDS.values_at(:tasks, :rake_tasks).flatten, %w[compile]],
      generator: [RUBY_SHARDS.fetch(:generator), %w[compile]],
      parity: [TEST_SUITES.fetch(:parity), %w[compile reference:love]],
    }.each do |name, (globs, prerequisites)|
      TestFiles::Task.create(name) do |t|
        t.test_globs = globs
        t.extra_args = ["--exclude", QUICK_EXCLUDE]
      end
      task name => prerequisites
    end

    desc "Run a part of the native tests against Lota::Native built with ASan and UBSan"
    task sanitized: %w[compile compile:sanitized] do
      command = SANITIZED.command(TestFiles.of(QUICK_SANITIZED), load_path: %w[lib test])
      sh(*command) { |passed, status| TestFiles.check(passed, status, command) }
    end
  end
end
