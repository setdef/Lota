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
