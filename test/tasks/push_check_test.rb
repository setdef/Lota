# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/push_check"
require "stringio"

# PushCheck decides which checks a push gets from the paths its commits
# change, and runs them at once, ending them all when one fails.
class PushCheckTest < Minitest::Test
  RANGE = "aaa..bbb"
  KNOWN = %w[lib/lota.rb lib/lota/rubocop.rb sig/lota.rbs tasks/gate.rake README.md].freeze

  LICENSING = "reuse:changed[#{RANGE}]"
  RUBOCOP = "rubocop:changed[#{RANGE}]"
  RED = "red_before_green:apart[#{RANGE}]"

  def check(changed) = PushCheck.new(range: RANGE, changed:, known: KNOWN)

  def names(changed) = check(changed).steps.map(&:name)

  def test_a_change_to_a_task_is_linted_unit_tested_licensed_and_checked_red_before_green
    assert_equal [RUBOCOP, "test:unit", LICENSING, RED],
      names(%w[tasks/gate.rake])
    assert_equal %w[tasks/gate.rake], check(%w[tasks/gate.rake]).linted
  end

  def test_a_change_to_typed_code_or_its_signatures_is_type_checked_too
    assert_includes names(%w[lib/lota.rb]), "steep"
    assert_includes names(%w[sig/lota.rbs]), "steep"
    assert_includes names(%w[Steepfile]), "steep"
    assert_includes names(%w[rbs_exceptions.rb]), "steep"
    assert_includes names(%w[Gemfile.lock]), "steep"
    refute_includes names(%w[tasks/gate.rake]), "steep"
  end

  def test_a_change_to_rubocops_settings_or_lotas_cops_lints_every_file_git_knows
    assert_equal KNOWN, check(%w[.rubocop.yml]).linted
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

  # RuboCop given no file inspects every file under the folder, untracked
  # ones too, so with nothing for it, it does not run; the rest still do.
  # A mistake there stops every release, or gives one the wrong version.
  def test_a_change_to_the_changelog_or_cutters_settings_is_checked_as_cutter_reads_them
    assert_includes names(%w[CHANGELOG.md]), "lint:changelog"
    assert_includes names(%w[.config/cutter.yml]), "lint:changelog"
    refute_includes names(%w[README.md test/tasks/changelog_test.rb]), "lint:changelog"
  end

  def test_the_changelogs_check_asks_for_cutters_command_line
    step = check(%w[CHANGELOG.md]).steps.find { |candidate| candidate.name == "lint:changelog" }

    assert_equal %w[github:setdef/Cutter], step.tools
  end

  def test_a_change_to_no_file_git_knows_runs_no_rubocop_but_still_the_unit_tests_and_licensing
    rest = ["test:unit", LICENSING, "red_before_green:apart[#{RANGE}]"]
    assert_equal rest, names(%w[scratch/out.txt])
    assert_equal rest, names([])
  end

  # Stands in for a check's process: +looks+ says how many times it is
  # found running before it ends, passing or not.
  class FakeChild
    Status = Data.define(:success?)

    attr_reader :output

    def initialize(looks: 0, passes: true, output: "its output\n")
      @looks = looks
      @passes = passes
      @output = output
      @ended = false
    end

    def status = ((@looks -= 1) < 0) ? Status.new(success?: @passes) : nil

    def open? = false

    def end_group = @ended = true

    def ended? = @ended
  end

  Clock = Data.define(:now)

  # Runs the checks a change to a task gets, each as the child +children+
  # holds for its name; answers whether they passed, what was printed, and
  # the names of those started, in order.
  def run_checks(clock: Clock.new(now: 1.5), **children)
    out = StringIO.new
    started = []
    passed = check(%w[tasks/gate.rake]).run(out:, clock:, pause: -> (_) {}) do |step|
      started << step.name
      children.fetch(step.name) { FakeChild.new }
    end
    [passed, out.string, started]
  end

  def test_every_check_runs_and_says_what_it_printed_and_how_long_it_took
    passed, out, started = run_checks("test:unit" => FakeChild.new(looks: 1, output: "433 runs\n"))

    assert passed
    assert_equal [RUBOCOP, "test:unit", LICENSING, RED], started
    assert_includes out, "433 runs\npush_check: test:unit passed in 0.0s\n"
  end

  def test_a_check_that_fails_ends_those_still_running
    unit, red = Array.new(2) { FakeChild.new(looks: 1000) }
    passed, out, = run_checks(LICENSING => FakeChild.new(passes: false), "test:unit" => unit, RED => red)

    refute passed
    assert_predicate unit, :ended?
    assert_predicate red, :ended?
    assert_includes out, "push_check: #{LICENSING} failed"
  end

  # A clock ten seconds later at each look.
  class SlowClock
    def now = @now = (@now || -10) + 10
  end

  def test_checks_that_run_past_the_limit_are_ended_and_named_and_fail
    unit = FakeChild.new(looks: 1000)
    passed, out, = run_checks(clock: SlowClock.new, **{ "test:unit" => unit })

    refute passed
    assert_predicate unit, :ended?
    assert_includes out, "push_check: ended test:unit, still running after 60 seconds"
  end

  # The API is what sig/ declares, and CHANGELOG.md marks what breaks it, at
  # the commit the push ends at.
  def test_a_change_to_the_signatures_or_the_changelog_checks_the_api_of_the_commit_pushed
    %w[sig/lota.rbs CHANGELOG.md].each { |path| assert_includes names([path]), "api:check[bbb]", path }
    refute names(%w[lib/lota.rb]).any? { |name| name.start_with?("api:check") }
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
      sig/lota/native/generated.rbs
      lib/lota/error_message/names.rb
      lib/lota/rubocop/rule_four_methods.rb
      mise.lock
    ].each do |path|
      step = check([path]).steps.find { |candidate| candidate.name == "bindings:check" }
      assert_equal %w[pipx:clang-format], step&.tools, path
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
      step = check([path]).steps.find { |candidate| candidate.name == "engine:sources:check" }
      assert_equal %w[cmake ninja], step&.tools, path
    end
    refute_includes names(%w[ext/lota/engine/dependencies_linux.cmake]), "engine:sources:check"
  end

  CPP = %w[cpp:format cpp:no_nolint].freeze

  # clang-format and the NOLINT check refuse what the push brings to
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
      cpp_exceptions.rb
      tasks/cpp_gates.rb
      tasks/cpp.rake
      tasks/lint.rb
    ].each do |path|
      assert_equal CPP, names([path]) & CPP, path
    end
    assert_empty names(%w[lib/lota.rb tasks/gate.rake ext/lota/extconf.rb README.md]) & CPP
  end

  # The hook asks mise for clang-format only when a push needs it, so a
  # push that changes no C++ doesn't wait for it to install.
  def test_only_clang_format_asks_for_a_tool
    with, without = check(%w[ext/lota/native/audio.cpp lib/lota.rb]).steps.partition { |step| step.name == "cpp:format" }

    assert_equal [%w[pipx:clang-format]], with.map(&:tools)
    assert(without.all? { |step| step.tools.empty? })
  end

  def test_under_the_hooks_mise_a_step_with_tools_runs_in_a_mise_that_has_them
    step = check(%w[ext/lota/native/audio.cpp]).steps.find { |candidate| candidate.name == "cpp:format" }
    env = { "LOTA_UNDER_MISE" => "1", "MISE_ENABLE_TOOLS" => "ruby,uv" }
    rake = %w[ruby rake]

    assert_equal [{ "MISE_ENABLE_TOOLS" => "ruby,uv,pipx:clang-format" }, %w[mise x -- bundle exec rake cpp:format]],
      PushCheck.command(step, env, rake:)
    assert_equal [{}, %w[ruby rake cpp:format]], PushCheck.command(step, {}, rake:)
    assert_equal [{}, %w[ruby rake test:unit]], PushCheck.command(check([]).steps.first, env, rake:)
  end
end
