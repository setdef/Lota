# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "mac_desktop"
require_relative "push_check"
require_relative "test_files"
require_relative "test_pool"
require_relative "windows_excluded"

# Clear the default test task created by Minitest::TestTask if it exists
Rake::Task["test"].clear if Rake::Task.task_defined?("test")

# What each suite runs. test/sanitizers holds the tests that deliberately
# corrupt memory, which only the sanitized build may run; every other test
# runs in test:ruby. test/native and test/lovetest, the translated Lövetest
# tests, run in both, so the window and the renderer run under the
# sanitizers too.
# test/parity holds the parity harness, which runs games in
# the reference love as well as in Lota, so it runs in test:parity, once
# that love is built.
TEST_SUITES = {
  ruby: %w[test/*_test.rb test/native/**/*_test.rb test/lovetest/**/*_test.rb test/tasks/**/*_test.rb],
  native: %w[test/native/**/*_test.rb test/lovetest/**/*_test.rb test/sanitizers/**/*_test.rb],
  parity: %w[test/parity/**/*_test.rb],
}.freeze

# The unit tier: the test files whose every test is a unit test, which
# loads no native extension, starts no process, opens no socket, and never
# sleeps, so it takes milliseconds. rake test:unit runs them with nothing
# built, under test/unit_guard.rb, which fails a test that does any of
# those. Every other test is an integration test: it needs the build, a
# process of its own, or the machine.
UNIT_TESTS = %w[
  test/app_test.rb
  test/archive_test.rb
  test/arg_test.rb
  test/argument_count_test.rb
  test/cli_test.rb
  test/fuse_node_test.rb
  test/fuser_test.rb
  test/left_state_test.rb
  test/list_argument_test.rb
  test/lua_test.rb
  test/mutation_process_test.rb
  test/no_game_test.rb
  test/notices_test.rb
  test/restart_snapshot_test.rb
  test/restart_test.rb
  test/rubocop_test.rb
  test/test_audio_test.rb
  test/translation_examples_test.rb
  test/variant_test.rb
  test/version_test.rb
  test/lovetest/lovetest_skips_test.rb
  test/tasks/android_build_test.rb
  test/tasks/android_player_app_test.rb
  test/tasks/api_check_test.rb
  test/tasks/api_diff_test.rb
  test/tasks/binding_source_files_test.rb
  test/tasks/ccache_test.rb
  test/tasks/changelog_test.rb
  test/tasks/cmake_command_test.rb
  test/tasks/cmake_makefile_test.rb
  test/tasks/coverage_floors_test.rb
  test/tasks/cpp_result_test.rb
  test/tasks/executable_test.rb
  test/tasks/ios_build_test.rb
  test/tasks/ios_kit_test.rb
  test/tasks/jobs_test.rb
  test/tasks/licensing_test.rb
  test/tasks/linux_packages/computer_test.rb
  test/tasks/linux_packages/links_test.rb
  test/tasks/linux_packages/setup_test.rb
  test/tasks/linux_packages_test.rb
  test/tasks/locked_gems_test.rb
  test/tasks/lovetest_delivery_test.rb
  test/tasks/no_build_test.rb
  test/tasks/package_dependencies_test.rb
  test/tasks/mutation_test.rb
  test/tasks/native_format_pe_test.rb
  test/tasks/package_summary_test.rb
  test/tasks/phone_engine_build_test.rb
  test/tasks/phone_engine_test.rb
  test/tasks/phone_extension_test.rb
  test/tasks/phone_host_test.rb
  test/tasks/phone_notices_test.rb
  test/tasks/player_app_test.rb
  test/tasks/push_check_test.rb
  test/tasks/rbs_parity_test.rb
  test/tasks/release_apps_test.rb
  test/tasks/release_engines_test.rb
  test/tasks/release_ruby_test.rb
  test/tasks/reuse_report_test.rb
  test/tasks/ruby_header_test.rb
  test/tasks/same_binary_test.rb
  test/tasks/signature_sides_test.rb
  test/tasks/test_files_test.rb
  test/tasks/test_pool_test.rb
  test/tasks/test_start_test.rb
  test/tasks/tool_build_test.rb
  test/tasks/tool_stamp_test.rb
  test/tasks/windows_desktop_test.rb
  test/tasks/windows_excluded_test.rb
  test/tasks/windows_test_run_test.rb
  test/tasks/workflow_checkouts_test.rb
  test/tasks/workflow_limits_test.rb
  test/tasks/workflow_runs_test.rb
  test/tasks/wrap_messages_test.rb
].freeze

# What test:unit loads before its tests.
UNIT_PRELUDE = %(require "unit_guard"; UnitGuard.install)

# The gate runs test:ruby as the shards below, which together hold exactly
# its files, so that it runs them at the same time (tasks/gate.rake). The
# unit tests are a shard, run as test:unit runs them; the generator's
# tests and rake_tasks_test.rb, the slowest, are shards of their own;
# test/tasks/rake_tasks_test.rb also runs the C++ gates and the sanitized
# suite.
RUBY_SHARDS = {
  unit: UNIT_TESTS,
  generator: %w[test/tasks/bindings/**/*_test.rb],
  rake_tasks: %w[test/tasks/rake_tasks_test.rb],
}.then do |shards|
  taken = shards.values.flat_map { |globs| Dir[*globs] }
  shards.merge(
    tasks: (Dir["test/tasks/**/*_test.rb"] - taken).sort,
    native: (Dir[*TEST_SUITES.fetch(:ruby)] - taken - Dir["test/tasks/**/*_test.rb"]).sort
  ).freeze
end

# The gate runs test:parity as shards, which together hold exactly its
# files, since the harness was the gate's longest check: LÖVE's run of
# Gravity-Wars, which every test of gravity_wars_test.rb shares, took
# about as long in the gate as every other parity test together.
# FLASH-BLIP's menus have a shard of their own, since the rest of the
# harness leaves too little of a lane's time limit for them.
PARITY_SHARDS = {
  gravity_wars: %w[test/parity/gravity_wars_test.rb],
  flash_blip_menus: %w[test/parity/flash_blip_menus_test.rb],
}.then do |shards|
  shards.merge(parity: (Dir[*TEST_SUITES.fetch(:parity)] - shards.values.flat_map { |globs| Dir[*globs] }).sort).freeze
end

# The parity harness's own unit tests, which run neither the reference
# love nor a game and draw nothing, so rake red_before_green checks them
# as it checks test:ruby's (tasks/red_before_green.rake). A test of
# theirs that does run the reference love goes unchecked there
# (RedBeforeGreen::NEEDS_REFERENCE).
PARITY_UNITS = %w[
  test/parity/gpu_hang_test.rb
  test/parity/mismatch_message_test.rb
  test/parity/reference_cache_test.rb
  test/parity/run_test.rb
].freeze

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
  RakeTasksTest#test_the_native_suite_passes_under_the_sanitizers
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

# The test files that the checks before a push run beside the unit tests and
# the test files that the push adds or changes (tasks/push_check.rb): they
# show that Lota loads, opens a window, and runs a game. The README's games
# do, through the lota program. A file goes here only if the checks still
# take about a minute with it.
SMOKE_TESTS = %w[test/native/readme_games_test.rb].freeze

# rake test:at_once runs every test of test:ruby but the unit tests, and
# those named here and in MacDesktop and WindowsDesktop, and, on Windows, in
# WindowsExcluded, which don't run there; the checks before a push never run
# them either. test/tasks/rake_tasks_test.rb runs Lota's Rake tasks, the
# sanitized suite among them, for minutes.
AT_ONCE_LEAVES_OUT = %w[test/tasks/rake_tasks_test.rb].freeze

# The files of those tests that would keep one process running after the
# others end, and how many processes share each.
AT_ONCE_SLICES = {
  "test/native/lota_run_test.rb" => 14,
  "test/native/thread_module_test.rb" => 3,
  "test/fuse_test.rb" => 6,
  "test/tasks/native_gem_test.rb" => 3,
}.freeze

# The test files that no run of several processes takes on this system.
def at_once_never
  never = UNIT_TESTS + AT_ONCE_LEAVES_OUT
  Gem.win_platform? ? never + WindowsExcluded::FILES.keys : never
end

# The files rake test:at_once runs on this system.
def at_once_files
  files = TestFiles.of(TEST_SUITES.fetch(:ruby)) - at_once_never
  raise ArgumentError, "test:at_once runs none of the files TEST names" if files.empty?

  files
end

# The files the checks before a push run beside the unit tests, when the push
# changes +changed+.
def smoke_files(changed)
  TestFiles.smoke(changed, always: SMOKE_TESTS, suites: TEST_SUITES.fetch(:ruby) + PARITY_UNITS, never: at_once_never)
end

# Runs +files+ in several processes at once, and aborts when a test fails.
# +name+ is the task that runs them.
def run_at_once(files, name:)
  displays = ENV.fetch("LOTA_GATE_DISPLAYS", "").split
  workers = displays.empty? ? TestPool.workers : displays.size
  # Nothing the tests do then asks the person at the computer to step away.
  environment = TestFiles.environment.merge("DESKTOP_INPUT_QUIET" => "1")
  passed = TestPool.new(
    parts: TestPool.parts(files, slices: AT_ONCE_SLICES, workers:), workers:, displays:, environment:, name:,
    options: AT_ONCE_EXCLUDE ? ["--exclude", AT_ONCE_EXCLUDE] : []
  ).run
  abort "❌ #{name} failed" unless passed
end

# Minitest's --exclude pattern for rake test:at_once: the tests that need the
# desktop to themselves, which it leaves to CI, and on Windows those that
# don't run there. nil on Linux, where each process has a display.
AT_ONCE_EXCLUDE = { /darwin/ => MacDesktop.leave_out, /mingw/ => WindowsExcluded.at_once }
  .find { |system, _| RUBY_PLATFORM.match?(system) }&.last

# test:ruby includes a test that runs test:native (test/tasks/rake_tasks_test.rb),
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
    task(:built) { run_at_once(at_once_files, name: "test:at_once") }
  end

  namespace :smoke do
    # The smoke tier's tests but the unit tests, for rake push_check, which
    # has built what they load.
    task(:built, [:range]) { |_task, args| run_at_once(smoke_files(PushCheck.changes(Dir.pwd, args.fetch(:range))), name: "test:smoke") }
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
