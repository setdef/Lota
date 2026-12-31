# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "windows_desktop"

# The tests of test:ruby that the Windows checks
# (.github/windows_checks.rb tests) and, on Windows, rake test:at_once leave
# out, each by name and with its reason: a whole file in FILES, or some of a
# file's tests in GROUPS. The unit tests run there all the same. "The tests'
# PATH" is the one the Windows checks run their tests with
# (.github/workflows/windows.yml), which has MSYS2's compiler and none of
# its other programs.
module WindowsExcluded
  extend DesktopTests

  NO_PATCH = "patch, which the tests' PATH has none of"
  NO_BUNDLE = "the whole bundle, which the Windows build job doesn't install"
  NO_SHEBANG = "which Windows can't start by its #! line"
  NO_PARITY = "the parity harness and its reference love haven't been ported to Windows"

  # Each file that is left out whole, with why.
  FILES = {
    "test/game_signatures_test.rb" => "it runs Steep under #{NO_BUNDLE}",
    "test/native/bundle_test.rb" => "it reads rpaths and dynamic symbols, which Windows has none of; " \
      "the closure and load checks read the extension's DLLs instead",
    "test/tasks/apt_packages_test.rb" => "it runs bin/apt-packages, #{NO_SHEBANG}",
    "test/tasks/coreaudio_patch_test.rb" => "it applies a patch with #{NO_PATCH}",
    "test/tasks/licensing_bundle_test.rb" => "it asks Xcode for the files Apple's compiler read",
    "test/tasks/linux_build_test.rb" => "it builds Linux's libraries with make, which the tests' PATH has none of",
    "test/tasks/linux_packages/programs_test.rb" => "it runs bin/apt-packages, #{NO_SHEBANG}, and sh",
    "test/tasks/native_gem_test.rb" => "it builds the gem as macOS and Linux build it; the Windows build job " \
      "builds Windows' own",
    "test/tasks/phone_gem_test.rb" => "it runs the gem script beside Ruby, and this Ruby has gem.cmd alone",
    "test/tasks/prepush_hook_test.rb" => "it runs the checks before a push under #{NO_BUNDLE}",
    "test/tasks/rake_tasks_test.rb" => "it loads Lota's Rake tasks, which need #{NO_BUNDLE}",
    "test/tasks/reference_love_test.rb" => NO_PARITY,
    "test/tasks/reference_lovetest_test.rb" => NO_PARITY,
    "test/tasks/retry_test.rb" => "it runs bin/retry, #{NO_SHEBANG}",
    "test/tasks/sanitized_build_test.rb" => "it asks /usr/bin/c++ for AddressSanitizer's runtime",
    "test/tasks/sanitized_suite_test.rb" => "it loads Lota's Rake tasks, which need #{NO_BUNDLE}",
    "test/tasks/setup_test.rb" => "it runs bin/setup, #{NO_SHEBANG}; Windows has bin/setup.ps1",
    "test/tasks/vulkan_present_patch_test.rb" => "it applies a patch with #{NO_PATCH}",
    "test/tasks/vulkan_swap_chain_patches_test.rb" => "it applies patches with #{NO_PATCH}",
  }.freeze

  # The tests left out of files that otherwise run.
  GROUPS = [
    DesktopTests::Group.new(
      file: "test/tasks/bench_test.rb",
      tests: %w[
        BenchTest#test_publish_writes_the_report_of_what_ran_before_it_raises_for_what_failed
        BenchTest#test_a_phone_run_fails_when_it_reports_another_jit_than_a_phone_has
        BenchTest#test_a_phone_is_named_by_its_model_and_system_as_devicectl_describes_it
        BenchTest#test_a_phone_runs_each_scenario_in_its_engines_app_and_copies_the_report_from_its_save_directory
        BenchTest#test_a_phone_run_whose_report_never_comes_fails_once_its_time_is_up_and_ends_the_app
        BenchTest#test_a_phone_run_never_copies_back_an_earlier_runs_report
        BenchTest#test_a_phone_run_asks_again_for_a_report_that_is_not_there_yet
        BenchTest#test_spawn_kills_a_run_that_takes_too_long
        BenchTest#test_spawn_kills_a_run_once_its_seconds_have_passed
        BenchTest#test_spawn_asks_a_run_that_takes_too_long_where_it_is_before_killing_it
        BenchTest#test_the_runner_fails_with_the_output_of_a_failed_run
        BenchTest#test_a_phone_that_devicectl_cannot_describe_fails_with_what_it_said
        BenchTest#test_an_app_that_does_not_launch_fails_the_run_and_is_neither_read_nor_ended
        BenchTest#test_a_launch_that_never_answers_is_a_run_that_ran_too_long
        BenchTest#test_a_launch_that_names_no_process_leaves_none_to_end
        BenchTest#test_a_copy_that_never_answers_ends_the_run_once_its_time_is_up
        BenchTest#test_a_scenario_of_an_engine_with_no_app_raises_for_that_engine
        BenchTest#test_an_interrupted_wait_kills_the_run_it_waited_for
        BenchTest#test_a_run_that_has_gone_is_not_asked_where_it_is
        BenchTest#test_the_runner_fails_a_run_that_succeeds_and_writes_no_report
        BenchTest#test_the_runner_measures_the_scenarios_after_one_that_fails
        BenchTest#test_the_runner_keeps_the_run_with_the_shortest_draw_loop
        BenchTest#test_the_runner_fails_a_run_that_reports_another_jit_than_it_was_asked_for
        BenchTest#test_the_runner_says_how_long_a_stopped_run_ran_what_it_printed_and_where_it_got_to
      ],
      reason: "they start a run with Bench.spawn, which asks for a process group with pgroup, an option Ruby " \
        "on Windows refuses"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/bench_test.rb",
      tests: %w[BenchTest#test_a_game_runs_its_parity_script_in_the_timing_mode_with_the_harness_libraries],
      reason: "it splits a list of libraries at each colon, and a Windows path has one after its drive"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/bench_test.rb",
      tests: %w[BenchTest#test_the_machine_names_the_processor_the_system_and_the_commits],
      reason: "it asks sysctl for the processor, which Windows has none of"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/bench_test.rb",
      tests: %w[BenchTest#test_the_recorder_names_what_caused_each_major_collection_in_its_frames],
      reason: "it counts the major collections of its frames, and on Windows some runs have one more, for old objects"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/cpp_gates_test.rb",
      tests: %w[
        CppGatesTest#test_tidy_checks_each_source_and_reports_every_failure_in_order
        CppGatesTest#test_tidy_checks_headers_under_ext_only
        CppGatesTest#test_tidy_passes_a_clean_file
        CppGatesTest#test_tidy_fails_a_file_with_warnings
      ],
      reason: "they run clang-tidy, which has no wheel for Windows on ARM64"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/extconf_test.rb",
      tests: %w[
        ExtconfTest#test_options_turn_on_the_test_extension_and_the_sanitizers
        ExtconfTest#test_it_configures_cmake_with_this_ruby_and_the_pinned_rice
        ExtconfTest#test_the_makefile_builds_with_cmake_and_installs_the_bundle
        ExtconfTest#test_a_tree_whose_ninja_moved_configures_with_the_ninja_on_path
      ],
      reason: "they configure the engine, whose patches CMake applies with #{NO_PATCH}"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/extconf_test.rb",
      tests: %w[
        ExtconfTest#test_a_tree_configured_with_a_launcher_configures_without_one_when_the_environment_has_none
        ExtconfTest#test_a_tree_whose_compiler_launcher_moved_configures_with_the_one_in_the_environment
      ],
      reason: "their compiler launcher is a shell script, #{NO_SHEBANG}"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/gate_test.rb",
      tests: %w[GateTest#test_a_check_whose_output_outlives_its_process_times_out],
      reason: "it never ends on Windows, where the gate waits for output that what a check left running keeps open"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/gate_test.rb",
      tests: %w[
        GateTest#test_a_lane_past_its_budget_is_diagnosed_ended_and_marked_timed_out
        GateTest#test_a_failing_ps_is_reported_and_the_check_is_still_sampled
        GateTest#test_a_sampler_that_fails_says_so
        GateTest#test_a_stack_comes_from_the_first_sampler_the_system_has
      ],
      reason: "they expect ps and a stack sampler, which the tests' PATH has none of"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/gate_test.rb",
      tests: %w[
        GateTest#test_each_lane_runs_on_its_own_display
        GateTest#test_each_lane_with_a_display_of_its_own_has_its_own_desktop_input_lock
      ],
      reason: "they compare lines that a Ruby on Windows ends with CRLF"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/headless_test.rb",
      tests: %w[HeadlessTest#test_a_session_uses_a_bwrap_that_runs_and_says_when_it_has_none],
      reason: "its stand-in for bwrap is a script, #{NO_SHEBANG}"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/package_check_test.rb",
      tests: %w[
        PackageCheckTest#test_the_extension_needs_its_frameworks_and_theirs_beside_it_through_its_rpaths
        PackageCheckTest#test_each_dependency_is_a_framework_directory_that_exists
        PackageCheckTest#test_a_library_no_rpath_resolves_escapes_the_gem
        PackageCheckTest#test_a_library_that_resolves_outside_the_gem_escapes_it
      ],
      reason: "they read Mach-O libraries with otool, which is macOS's"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/release_test.rb",
      tests: %w[ReleaseTest#test_bundlers_release_task_that_would_publish_to_rubygems_is_not_run],
      reason: "it runs Bundler's release task under #{NO_BUNDLE}"
    ),
    DesktopTests::Group.new(
      file: "test/tasks/windows_build_test.rb",
      tests: %w[
        WindowsBuildTest#test_the_dependencies_build_each_archive_with_its_options_and_then_are_current
        WindowsBuildTest#test_a_failing_step_raises_with_the_end_of_its_log
        WindowsBuildTest#test_the_archives_are_megasources_sdl_and_the_releases_love_appimage_sources_makefile_names
      ],
      reason: "they run make and sh, which the tests' PATH has none of"
    ),
  ].freeze

  # Minitest's --exclude pattern for rake test:at_once on Windows, which also
  # leaves out the tests that need the desktop to themselves.
  def self.at_once = leave_out(WindowsDesktop.leave_out)

  # A line for each file and each group left out, with its reason.
  def self.report
    [*FILES, *GROUPS.map { |group| [group.tests.join(", "), group.reason] }]
      .map { |name, reason| "Not run: #{name}, #{reason}" }
  end
end
