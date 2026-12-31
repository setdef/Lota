# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Which test files each suite, shard, and tier takes (tasks/test.rake),
# apart from the tasks, so that a unit test can compare the lists with the
# files there are without loading Rake's tasks.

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
  test/doc_comments_test.rb
  test/fuse_node_test.rb
  test/fuser_gems_test.rb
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
  test/tasks/at_once_test.rb
  test/tasks/binding_source_files_test.rb
  test/tasks/ccache_test.rb
  test/tasks/changelog_test.rb
  test/tasks/cmake_command_test.rb
  test/tasks/cmake_makefile_test.rb
  test/tasks/coverage_floors_test.rb
  test/tasks/cpp_result_test.rb
  test/tasks/executable_test.rb
  test/tasks/headless_session_test.rb
  test/tasks/ios_build_test.rb
  test/tasks/ios_kit_layout_test.rb
  test/tasks/ios_kit_simulator_test.rb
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
  test/tasks/package_check_runs_test.rb
  test/tasks/package_dependencies_test.rb
  test/tasks/mutation_test.rb
  test/tasks/native_format_pe_test.rb
  test/tasks/native_format_test.rb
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
  test/tasks/test_suites_test.rb
  test/tasks/tool_build_test.rb
  test/tasks/tool_stamp_test.rb
  test/tasks/windows_checks/compiled_notices_test.rb
  test/tasks/windows_checks/compiler_checks_test.rb
  test/tasks/windows_checks/dll_closure_test.rb
  test/tasks/windows_checks/dll_search_test.rb
  test/tasks/windows_checks/games_test.rb
  test/tasks/windows_checks/mesa_dlls_test.rb
  test/tasks/windows_desktop_test.rb
  test/tasks/windows_excluded_test.rb
  test/tasks/windows_test_run_test.rb
  test/tasks/workflow_checkouts_test.rb
  test/tasks/workflow_downloads_test.rb
  test/tasks/workflow_limits_test.rb
  test/tasks/workflow_runs_test.rb
  test/tasks/wrap_messages_test.rb
].freeze

# What test:unit loads before its tests.
UNIT_PRELUDE = %(require "unit_guard"; UnitGuard.install)

# The gate runs test:ruby as the shards below, which together hold exactly
# its files, so that it runs them at the same time (tasks/gate.rake). The
# unit tests are a shard, run as test:unit runs them; the generator's
# tests and the tests of Lota's Rake tasks, the slowest, are shards of their
# own; test/tasks/sanitized_suite_test.rb, in the latter, runs the sanitized
# suite.
RUBY_SHARDS = {
  unit: UNIT_TESTS,
  generator: %w[test/tasks/bindings/**/*_test.rb],
  rake_tasks: %w[test/tasks/rake_tasks_test.rb test/tasks/sanitized_suite_test.rb],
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
