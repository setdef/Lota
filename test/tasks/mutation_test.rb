# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/mutation"
require_relative "../replaced_method"
require "rake"

# Mutation runs pym, whose configuration and exit statuses decide what
# rake mutation says of the tests.
class MutationTest < Minitest::Test
  include ReplacedMethod

  ROOT = File.expand_path("../..", __dir__)

  def test_a_run_of_everything_is_held_to_the_limit_of_the_configuration
    assert_equal %w[pym verify --concurrency 6], Mutation.new([], displays: [], workers: 6).command
  end

  # One file's misses can be a larger share of its changes than all of
  # Lota's are.
  def test_a_run_of_a_few_files_has_no_limit
    assert_equal %w[pym verify --concurrency 6 --andon none --scope lib/lota/arg.rb,lib/lota/lua.rb],
      Mutation.new(%w[lib/lota/arg.rb lib/lota/lua.rb], displays: [], workers: 6).command
  end

  def test_each_process_has_a_display
    assert_equal %w[pym verify --concurrency 2], Mutation.new([], displays: %w[:300 :301]).command
  end

  def test_the_tests_are_told_that_pym_runs_them_and_leave_their_files_in_a_folder_that_goes
    folder = nil
    failure = run_with(true) do |environment|
      folder = environment.fetch("TMPDIR")
      assert File.directory?(folder)
      assert_equal "1", environment.fetch("LOTA_MUTATION")
    end

    assert_nil failure
    refute File.exist?(folder)
  end

  def test_a_failure_says_what_pyms_status_means
    assert_match(/miss more changes .* than the limit allows/, run_with(false, exitstatus: 1))
    assert_match(/couldn't finish/, run_with(false, exitstatus: 2))
    assert_match(/no pym on the PATH/, run_with(nil))
  end

  # A process that a signal ended has no exit status.
  def test_a_run_that_a_signal_ends_says_so
    assert_equal "pym ended before it finished (pid 7 SIGKILL (signal 9))",
      run_with(false, exitstatus: nil, to_s: "pid 7 SIGKILL (signal 9)")
  end

  def test_the_task_fails_as_pym_fails
    assert_nil start(true)
    _out, error = capture_io { assert_raises(SystemExit) { start(nil) } }

    assert_match(/\A❌ mutation: there is no pym/, error)
  end

  # rake "mutation[lib/lota/arg.rb,lib/lota/lua.rb]"
  def test_the_task_builds_lota_and_passes_the_files_it_is_given
    given = nil
    task = mutation_task("mutation")

    assert_equal ["compile"], task.prerequisites
    replacing(Mutation, :start, -> (files) { given = files }) { task.execute(arguments(task.arg_names)) }

    assert_equal %w[lib/lota/arg.rb lib/lota/lua.rb], given
  end

  def test_a_limit_higher_than_a_commit_had_it_fails
    assert_match(/is 15\.6, and a commit had 15\.5; it only goes down/, limit_failure("andon 15.6\n", "+andon 15.5\n"))
  end

  def test_a_limit_no_higher_than_any_commit_had_it_passes
    history = "+andon 15.4\n-andon 15.5\n+andon 15.5\n"

    assert_nil limit_failure("andon 15.4\n", history)
    assert_nil limit_failure("andon 9\n", history)
  end

  # A raise that a later commit took back doesn't let the limit back up.
  def test_a_limit_that_was_raised_and_lowered_again_passes
    assert_nil limit_failure("andon 15.5\n", "+andon 15.5\n-andon 20\n+andon 20\n-andon 15.5\n+andon 15.5\n")
  end

  # pym never pulls the andon cord with no limit, or with #null.
  def test_taking_the_limit_away_fails
    ["", "andon #null\n"].each { |config| assert_match(/has no limit, and a commit had 15\.5/, limit_failure(config, "+andon 15.5\n")) }
  end

  def test_with_no_limit_in_any_commit_there_is_nothing_to_raise
    assert_nil limit_failure("reporters json\n", "+reporters json\n")
  end

  # The commits that a shallow clone lacks may have had a lower limit.
  def test_a_clone_without_the_history_fails
    assert_match(/lacks commits/, limit_failure("andon 15.5\n", "+andon 15.5\n", shallow: "true\n"))
  end

  def test_a_git_that_fails_fails_the_check
    assert_match(/git rev-parse failed/, limit_failure("andon 15.5\n", "", succeeds: false))
  end

  def test_the_task_of_the_limit_checks_it
    checked = false
    task = mutation_task("mutation:limit")

    replacing(Mutation::Limit, :check, -> { checked = true }) { task.execute }

    assert checked
  end

  # What pym verifies only ever grows.
  def test_the_configuration_leaves_out_only_what_has_its_reason_on_record
    selection = Mutation::Scope.selection(File.read(File.join(ROOT, Mutation::Limit::CONFIG)))

    assert_empty (selection - Mutation::Scope::NODES) | (Mutation::Scope::NODES - selection), "Mutation::Scope has no reason for these"
    assert_equal Mutation::Scope::NODES.size, selection.size
  end

  def test_each_file_and_pattern_left_out_still_names_something
    left_out = Mutation::Scope::FILES.keys + Mutation::Scope::TESTS.keys - ["test/games/**/*_test.rb"]

    assert_empty left_out.select { |pattern| Dir.glob(pattern, base: ROOT).empty? }
  end

  def test_anything_else_that_narrows_what_pym_verifies_is_part_of_the_selection
    lines = ["permit StringLiteral", "ignore-static #true", "green-rabbit-test-only #true", "allow-empty #true"]
    lines += ["incremental #true", 'scope "lib/lota/arg.rb"', "/-", "andon #null"]
    lines.each do |line|
      assert_equal [line], Mutation::Scope.selection("// #{line}\n\n  #{line}\nandon 12.8\ntimeout-ms 20000\n")
    end
  end

  def test_each_permit_in_lib_gives_its_reason
    unexplained = Dir.glob("lib/**/*.rb", base: ROOT).flat_map do |file|
      File.foreach(File.join(ROOT, file)).with_index(1).filter_map { |line, number| "#{file}:#{number}" if line.match?(Mutation::Scope::UNEXPLAINED_PERMIT) }
    end

    assert_empty unexplained
  end

  def test_a_permit_with_no_reason_is_told_from_one_with_its_reason
    permit = %w[# pym permit].join(" ")
    ["#{permit} all", "#{permit} next-line StringLiteral:  ", "x = 1 #{permit} all (why)"].each do |line|
      assert_match Mutation::Scope::UNEXPLAINED_PERMIT, line
    end
    ["#{permit} all: generated", "#{permit} next-line StringLiteral, Regex: no game sees it", "# pym end permit all"].each do |line|
      refute_match Mutation::Scope::UNEXPLAINED_PERMIT, line
    end
  end

  # What the check of the limit says when it fails, or nil, with +config+
  # in the configuration file and +history+ as the patches of its commits.
  private def limit_failure(config, history, shallow: "false\n", succeeds: true)
    status = Struct.new(:success?).new(succeeds)
    capture = -> (_git, command, *) { [(command == "rev-parse") ? shallow : history, status] }
    error = nil
    capture_io do
      Mutation::Limit.check(config:, capture:)
    rescue SystemExit => e
      error = e.message
    end
    error
  end

  private def mutation_task(name)
    Rake.with_application { Rake.load_rakefile(File.expand_path("../../tasks/mutation.rake", __dir__)) }[name]
  end

  private def arguments(names) = Rake::TaskArguments.new(names, %w[lib/lota/arg.rb lib/lota/lua.rb])

  # What a run says whose pym +passed+, as Kernel#system answers, and ended
  # with +status+. The block gets the environment pym started in.
  private def run_with(passed, **status, &seen)
    system = -> (environment, *) { passed.tap { seen&.call(environment) } }
    Mutation.new([], displays: [], workers: 1).run(system:, status: -> { Struct.new(*status.keys).new(*status.values) })
  end

  private def start(passed) = Mutation.start([], displays: %w[:300], system: -> (*) { passed })
end
