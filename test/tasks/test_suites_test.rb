# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/at_once"
require_relative "../../tasks/test_suites"

# The lists of test files agree with the files there are, so a test file
# that is added, moved, or deleted still runs, and runs once.
class TestSuitesTest < Minitest::Test
  # Every test runs somewhere, and the deliberate memory bugs only where
  # the sanitizers catch them.
  def test_every_test_file_belongs_to_a_suite
    ruby, native, parity = %i[ruby native parity].map { |suite| files(TEST_SUITES.fetch(suite)) }

    assert_empty files(%w[test/**/*_test.rb]) - ruby - native - parity
    assert_includes parity, "test/parity/arkanoid_test.rb"
    assert_empty ruby & parity
    assert_empty ruby.grep(%r{\Atest/sanitizers/})
    refute_empty native.grep(%r{\Atest/sanitizers/})
    assert_includes ruby, "test/native/memory_test.rb"
    assert_includes native, "test/native/memory_test.rb"
  end

  # The gate runs test:ruby and test:parity as shards, so the shards of each
  # must hold exactly its files, each once.
  def test_the_shards_hold_exactly_the_files_of_their_suites
    { ruby: RUBY_SHARDS, parity: PARITY_SHARDS }.each do |suite, shards|
      shared = shards.values.flat_map { |globs| files(globs) }

      assert_equal files(TEST_SUITES.fetch(suite)), shared.sort, suite
      assert_equal shared.uniq, shared, suite
    end
  end

  # rake test:at_once, after the unit tests, runs every file of test:ruby but
  # test/tasks/sanitized_suite_test.rb, on each system but Windows.
  def test_the_unit_tests_and_at_once_run_every_test_file_but_the_sanitized_suites
    at_once = AtOnce.new(suite: TEST_SUITES.fetch(:ruby), units: UNIT_TESTS, harness_units: PARITY_UNITS, env: {},
      platform: "x86_64-linux")
    run = Dir.chdir(TreeHelper::ROOT) { UNIT_TESTS + at_once.files }

    assert_equal %w[test/tasks/sanitized_suite_test.rb], files(TEST_SUITES.fetch(:ruby)) - run
    assert_empty AtOnce::SLICES.keys - run
    assert_equal run.uniq, run
  end

  # A file the smoke tier names and nothing has would check nothing.
  def test_every_test_the_smoke_tier_always_runs_is_a_file_of_the_suite
    assert_empty (AtOnce::SMOKE_TESTS + AtOnce::LISTING_TESTS) - files(TEST_SUITES.fetch(:ruby))
  end

  # The native suite starts every process with posix_spawn, through
  # NativeHelper#capture2e: under rake test:native, a forked child can die
  # before it runs the command (LotaNativeTest.spawn). On Windows, where
  # Ruby never forks, Process.spawn starts it, in windows_support.rb,
  # which only Windows loads. A unit test among the suite's files starts
  # no process at all, which test/unit_guard.rb holds it to, so its text
  # is not searched: the words of LÖVE's it quotes may say "system".
  def test_no_native_suite_file_forks
    forks = %r{\bOpen3\b|\bIO\.popen\b|\bProcess\.spawn\b|(?<![./\w])(?:spawn|system|fork)\b|`|%x}
    native = files(TEST_SUITES.fetch(:native) + ["test/native/native_helper.rb"]) - UNIT_TESTS
    forking = native.select do |path|
      File.readlines(File.join(TreeHelper::ROOT, path), encoding: Encoding::UTF_8).grep_v(/\A\s*#/).join.match?(forks)
    end

    refute_empty native
    assert_empty forking
  end

  # The paths of the files +globs+ match in the repository, sorted.
  private def files(globs) = Dir.glob(globs, base: TreeHelper::ROOT).sort
end
