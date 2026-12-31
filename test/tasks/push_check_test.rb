# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/push_check"
require "stringio"

# PushCheck decides which checks a push gets from the paths its commits
# change, and runs them at once, each to its end.
class PushCheckTest < Minitest::Test
  RANGE = "aaa..bbb"
  KNOWN = %w[lib/lota.rb lib/lota/rubocop.rb sig/lota.rbs tasks/gate.rake README.md].freeze

  LICENSING = "reuse:changed[#{RANGE}]"
  ALIBI = "lint:alibi"
  CROSSLINT = "lint:crosslint"
  CUTTER = "lint:cutter"
  RUBOCOP = "rubocop:changed[#{RANGE}]"
  RED = "red_before_green:apart[#{RANGE}]"
  SMOKE = "test:smoke:built[#{RANGE}]"

  def check(changed) = PushCheck.new(range: RANGE, changed:, known: KNOWN)

  def names(changed) = check(changed).steps.map(&:name)

  def test_a_change_to_a_task_is_linted_unit_tested_licensed_and_checked_red_before_green
    assert_equal [RUBOCOP, "test:unit", SMOKE, LICENSING, ALIBI, CROSSLINT, CUTTER, RED],
      names(%w[tasks/gate.rake])
    assert_equal %w[tasks/gate.rake], check(%w[tasks/gate.rake]).linted
  end

  def test_a_change_to_typed_code_or_its_signatures_is_type_checked_too
    assert_includes names(%w[lib/lota.rb]), "steep"
    assert_includes names(%w[sig/lota.rbs]), "steep"
    assert_includes names(%w[Steepfile]), "steep"
    assert_includes names(%w[Gemfile.lock]), "steep"
    refute_includes names(%w[tasks/gate.rake]), "steep"
  end

  def test_a_change_to_rubocops_settings_or_lotas_cops_lints_every_file_git_knows
    assert_equal KNOWN, check(%w[.rubocop.yml]).linted
    assert_equal KNOWN, check(%w[ext/lota/.rubocop.yml]).linted
    assert_equal KNOWN, check(%w[lib/lota/rubocop.rb]).linted
    assert_equal KNOWN, check(%w[lib/lota/rubocop/cop.rb]).linted
    assert_equal KNOWN, check(%w[vendor/goodcop/base.yml]).linted
  end

  # Gemfile.lock pins some ninety gems, few of which RuboCop runs.
  def test_a_change_to_the_gems_lints_every_file_only_when_rubocops_own_change
    changed = %w[Gemfile.lock lib/lota.rb]

    assert_equal %w[lib/lota.rb], check(changed).linted
    assert_equal KNOWN, PushCheck.new(range: RANGE, changed:, known: KNOWN, linter_changed: true).linted
  end

  def test_a_change_to_the_licenses_or_their_settings_checks_the_licensing_of_every_file
    assert_includes names(%w[REUSE.toml]), "reuse:lint"
    assert_includes names(%w[LICENSES/MIT.txt]), "reuse:lint"
    refute_includes names(%w[lib/lota.rb]), "reuse:lint"
  end

  # The licensing check reads each file's header as reuse:normalize_ruby
  # writes it, so a change to that layout reads every file.
  def test_a_change_to_the_headers_layout_checks_every_file
    assert_includes names(%w[tasks/ruby_header.rb]), "reuse:lint"
  end

  def test_a_change_to_the_version_or_the_pin_of_ruby_checks_that_1_0_0_would_ship_on_a_released_one
    ruby = "release:ruby[#{RANGE.split('..').last}]"

    assert_includes names(%w[lib/lota/version.rb]), ruby
    assert_includes names(%w[mise.lock]), ruby
    refute_includes names(%w[README.md]), ruby
  end

  # conveyance check reads the Ruby, the signatures, what RDoc leaves out,
  # and its settings.
  def test_a_change_to_the_ruby_or_the_signatures_checks_that_each_doc_comment_is_on_a_signature
    assert_includes names(%w[lib/lota.rb]), "lint:conveyance"
    assert_includes names(%w[sig/lota.rbs]), "lint:conveyance"
    assert_includes names(%w[.rdoc_options]), "lint:conveyance"
    assert_includes names(%w[.config/conveyance/config.kdl]), "lint:conveyance"
    refute_includes names(%w[tasks/gate.rake]), "lint:conveyance"
  end

  def test_a_change_to_the_coverage_floors_checks_that_none_allows_more
    assert_includes names(%w[.config/coverage/linux.yml]), "coverage:floors[#{RANGE}]"
    refute_includes names(%w[.config/cutter.yml]), "coverage:floors[#{RANGE}]"
  end

  # RuboCop given no file inspects every file under the folder, untracked
  # ones too, so with nothing for it, it does not run; the rest still do.
  def test_a_change_to_no_file_git_knows_runs_no_rubocop_but_still_the_tests_and_licensing
    rest = ["test:unit", SMOKE, LICENSING, ALIBI, CROSSLINT, CUTTER, "red_before_green:apart[#{RANGE}]"]
    assert_equal rest, names(%w[scratch/out.txt])
    assert_equal rest, names([])
  end

  # Stands in for a check's process: +looks+ says how many times it is
  # found running before it ends, passing or not.
  class FakeChild
    Status = Data.define(:exitstatus) do
      def success? = exitstatus.zero?
    end

    attr_reader :output

    def initialize(looks: 0, exits: 0, output: "its output\n")
      @looks = looks
      @exits = exits
      @output = output
      @ended = false
    end

    def status = ((@looks -= 1) < 0) ? Status.new(exitstatus: @exits) : nil

    def open? = false

    def end_group = @ended = true

    def ended? = @ended
  end

  Clock = Data.define(:now)

  # Runs the checks a change to a task gets, each as the child +children+
  # holds for its name; answers whether all passed, what was printed, and the names
  # of those started, in order.
  def run_checks(clock: Clock.new(now: 1.5), **children)
    out = StringIO.new
    started = []
    result = check(%w[tasks/gate.rake]).run(out:, clock:, pause: -> (_) {}) do |step|
      started << step.name
      children.fetch(step.name) { FakeChild.new }
    end
    [result, out.string, started]
  end

  # What starts with the build: every check that loads nothing it makes.
  BESIDE_BUILD = ["push_check:build", RUBOCOP, "test:unit", LICENSING, ALIBI, CROSSLINT, CUTTER, RED].freeze

  def test_every_check_runs_and_says_what_it_printed_and_how_long_it_took
    result, out, started = run_checks("test:unit" => FakeChild.new(looks: 1, output: "433 runs\n"))

    assert_same true, result
    assert_equal [*BESIDE_BUILD, SMOKE], started
    assert_includes out, "433 runs\npush_check: test:unit passed in 0.0s\n"
    refute_includes out, "more than the"
  end

  # One push shows all of its faults.
  def test_a_check_that_fails_lets_the_others_run_to_their_end_and_say_what_they_find
    unit = FakeChild.new(looks: 3)
    red = FakeChild.new(looks: 3, exits: 1, output: "never red\n")
    result, out, = run_checks(LICENSING => FakeChild.new(exits: 1), "test:unit" => unit, RED => red)

    assert_same false, result
    refute_predicate unit, :ended?
    assert_includes out, "push_check: #{LICENSING} failed"
    assert_includes out, "push_check: test:unit passed"
    assert_includes out, "never red\npush_check: #{RED} failed"
    assert_includes out, "push_check: #{SMOKE} passed"
  end

  # A check that takes long then costs the push no time beyond the build's.
  def test_the_checks_that_load_nothing_the_build_makes_start_beside_it
    result, out, started = run_checks("push_check:build" => FakeChild.new(looks: 3))

    assert_same true, result, out
    assert_operator out.index("test:unit passed"), :<, out.index("push_check:build passed"), out
    assert_equal SMOKE, started[BESIDE_BUILD.size]
  end

  # The tests would run against what an earlier commit built.
  def test_the_checks_that_load_the_build_never_start_when_it_fails
    result, out, started = run_checks("push_check:build" => FakeChild.new(exits: 1, output: "no compiler\n"),
      "test:unit" => FakeChild.new(looks: 3))

    assert_same false, result
    assert_equal BESIDE_BUILD, started
    assert_includes out, "no compiler\npush_check: push_check:build failed"
    assert_includes out, "push_check: test:unit passed"
  end

  # A build cut short could leave half-written files for the next one.
  def test_a_check_that_fails_beside_the_build_lets_it_finish_and_fails
    build = FakeChild.new(looks: 3)
    result, out, started = run_checks("push_check:build" => build, LICENSING => FakeChild.new(exits: 1))

    assert_same false, result
    refute_predicate build, :ended?
    assert_includes out, "push_check: push_check:build passed"
    assert_equal [*BESIDE_BUILD, SMOKE], started
  end

  # A computer that has never built Lota takes longer than the checks may.
  def test_the_build_has_a_limit_of_its_own_and_the_checks_time_starts_after_it
    result, out, = run_checks(:clock => SlowClock.new, "push_check:build" => FakeChild.new(looks: 20))

    assert_same true, result, out
    assert_match(/push_check: push_check:build passed in \d{3}\.0s/, out)
  end

  def test_a_build_that_hangs_is_ended
    build = FakeChild.new(looks: 10_000)
    result, out, started = run_checks(:clock => SlowClock.new, "push_check:build" => build)

    assert_same false, result
    assert_predicate build, :ended?
    assert_equal BESIDE_BUILD, started
    assert_includes out, "push_check: ended push_check:build, still running after #{PushCheck::BUILD_LIMIT} seconds"
  end

  # A clock ten seconds later at each look.
  class SlowClock
    def now = @now = (@now || -10) + 10
  end

  def test_a_check_that_hangs_is_ended_and_fails_with_what_it_printed
    unit = FakeChild.new(looks: 10_000, output: "running font_test.rb\n")
    result, out, started = run_checks(clock: SlowClock.new, **{ "test:unit" => unit })

    assert_same false, result
    assert_predicate unit, :ended?
    refute_includes started, "coverage:check"
    assert_includes out, "running font_test.rb\npush_check: ended test:unit, still running after #{PushCheck::LIMIT} seconds"
  end

  # On a busy computer every check takes longer, and the push is as good.
  def test_a_slow_check_runs_to_its_end_and_the_push_goes_out
    result, out, started = run_checks(clock: Ticking.new, **{ "test:unit" => FakeChild.new(looks: 70) })

    assert_same true, result, out
    assert_equal SMOKE, started.last
    assert_match(/^push_check: the build and the checks took \d+ seconds, more than the 60 a push should wait\./, out)
  end

  def test_the_last_lines_say_how_long_each_check_took_the_slowest_first
    _, out, = run_checks(clock: Ticking.new, **{ "test:unit" => FakeChild.new(looks: 20) })
    times = out[/how long each took:\n(.*)\z/m, 1].lines

    assert_equal BESIDE_BUILD.size + 1, times.size, out
    assert_match(/\A +\d+\.0s  test:unit\n\z/, times.first)
    assert_equal times.map(&:to_f).sort.reverse, times.map(&:to_f)
  end

  # A clock a second later at each look.
  class Ticking
    def now = @now = (@now || -1) + 1
  end

  # The whole wait is what a push costs, the build with it.
  def test_the_time_to_keep_to_counts_the_build
    _, out, = run_checks(:clock => SlowClock.new, "push_check:build" => FakeChild.new(looks: 20))

    assert_match(/^ +\d+\.0s  push_check:build$/, out)
    assert_match(/took \d{3} seconds, more than the 60/, out)
  end

  # The API is what sig/ declares outside of sig/_internal/, and CHANGELOG.md marks what breaks it, at
  # the commit the push ends at.
  def test_a_change_to_the_signatures_or_the_changelog_checks_the_api_of_the_commit_pushed
    %w[sig/lota.rbs CHANGELOG.md].each { |path| assert_includes names([path]), "api:check[bbb]", path }
    refute names(%w[lib/lota.rb sig/_internal/lota/lua.rbs]).any? { |name| name.start_with?("api:check") }
  end

  # CI's quick gate fails over a generated file that its task would write
  # differently, so a change to one, or to what it is written from, gets the
  # check that says so and names the task.
  def test_a_change_to_the_bindings_or_what_writes_them_checks_that_they_are_as_generated
    %w[
      vendor/love
      tasks/bindings/port.rb
      tasks/engine_sources.rb
      ext/lota/bindings.rb
      binding_exceptions.rb
      ext/.clang-format
      ext/lota/native/generated/audio.cpp
      sig/_internal/lota/native/generated.rbs
      lib/lota/error_message/names.rb
      lib/lota/rubocop/rule_four_methods.rb
      mise.lock
    ].each do |path|
      assert_includes names([path]), "bindings:check", path
    end
    refute_includes names(%w[ext/lota/native/audio.cpp lib/lota.rb]), "bindings:check"
  end

  def test_a_change_to_the_engines_source_lists_or_what_writes_them_checks_them
    %w[
      vendor/love
      tasks/engine_sources.rb
      tasks/engine.rake
      ext/lota/engine/sources_linux.cmake
      mise.toml
    ].each do |path|
      assert_includes names([path]), "engine:sources:check", path
    end
    refute_includes names(%w[ext/lota/engine/dependencies_linux.cmake]), "engine:sources:check"
  end

  # CI's quick gate compares sig/ with what Ruby says lib/ and the extension
  # define, so a binding that one of them lacks would fail it.
  def test_a_change_to_a_method_or_its_signature_compares_the_two
    %w[
      lib/lota/window.rb
      sig/lota/window.rbs
      ext/lota/native/window.cpp
      ext/lota/bindings.rb
      tasks/bindings/generator.rb
      tasks/rbs_parity.rb
      tasks/signature_sides.rb
      sig/_internal/lota/window.rbs
      tasks/steep.rake
      vendor/love
      Gemfile.lock
    ].each { |path| assert_includes check([path]).plan.after.map(&:name), "rbs:parity:built", path }
    refute_includes names(%w[tasks/gate.rake README.md test/native/font_test.rb]), "rbs:parity:built"
  end

  def test_a_change_to_what_rdoc_reads_checks_that_all_of_it_is_documented
    %w[lib/lota/app.rb sig/lota.rbs README.rdoc Rakefile .rdoc_options Gemfile.lock].each do |path|
      assert_includes names([path]), "rdoc:coverage", path
    end
    refute_includes names(%w[tasks/gate.rake test/version_test.rb ext/lota/native/font.cpp ext/lota/phone/ios.rb]), "rdoc:coverage"
  end

  def test_a_change_to_a_workflow_checks_the_workflows
    assert_includes names(%w[.github/workflows/ci.yml]), "lint:workflows"
    assert_includes names(%w[.github/actionlint.yaml]), "lint:workflows"
    refute_includes names(%w[lib/lota.rb .github/windows_checks.rb]), "lint:workflows"
  end

  def test_a_change_to_the_ruby_that_rubycritic_reads_is_critiqued
    %w[lib/lota.rb sig/lota.rbs Gemfile.lock].each { |path| assert_includes names([path]), "rubycritic", path }
    refute_includes names(%w[tasks/gate.rake test/version_test.rb]), "rubycritic"
  end

  # clang-tidy takes seconds for each source, and CI runs it after the push.
  def test_no_change_has_clang_tidy_run_before_a_push
    %w[ext/lota/native/joystick.cpp ext/lota/native/generated/audio.cpp ext/.clang-tidy].each do |path|
      refute names([path]).any? { |name| name.start_with?("cpp:tidy") }, path
    end
  end

  CPP = %w[cpp:format].freeze

  # clang-format refuses what the push brings to
  # Lota's C++, written or generated, before it lands: on 2026-11-19 an
  # edit to native_test.cpp failed clang-format after the push.
  def test_a_change_to_lotas_cpp_or_what_writes_or_checks_it_and_nothing_else_gets_the_cpp_checks
    %w[
      ext/lota/native/generated/audio.cpp
      ext/lota/native/generated/bindings.hpp
      ext/lota/native_test/native_test.cpp
      ext/lota/native/binding.hpp
      ext/lota/native_test/offline.mm
      tasks/bindings/generator.rb
      ext/.clang-tidy
      ext/.clang-format
      tasks/cpp_gates.rb
      tasks/cpp.rake
    ].each do |path|
      assert_equal CPP, names([path]) & CPP, path
    end
    assert_empty names(%w[lib/lota.rb tasks/gate.rake ext/lota/extconf.rb README.md]) & CPP
  end
end
