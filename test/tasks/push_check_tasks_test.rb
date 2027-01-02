# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/gate"
require_relative "../../tasks/push_check"
require "rubocop"

# The tasks of tasks/push_check.rake, with stand-ins for the checks and for
# RuboCop.
class PushCheckTasksTest < Minitest::Test
  include RakeFile

  rake_file "tasks/push_check.rake"

  Status = Data.define(:success?)

  # A process that has ended, having printed +output+.
  Ended = Data.define(:output, :status) do
    def finish_by(_deadline) = true
  end

  # Runs the block while the commits of a range pass +check+.
  def pushing(check, &)
    ranges = @ranges = []
    replacing(PushCheck, :of, -> (root, range) { ranges << [root, range]; check }, &)
  end

  # Runs the block while each process started is one of +children+.
  def starting(*children, &)
    started = @started = []
    replacing(Gate::Child, :new, -> (command, **) { started << command; children.shift }, &)
  end

  # A check whose steps run as its +step+ does, and which passes or not.
  def check(passed, step: "test:unit")
    Object.new.tap do |check|
      check.define_singleton_method(:run) do |out:, clock:, &start|
        out.puts clock
        start.call(PushCheck::Step.new(name: step))
        passed
      end
    end
  end

  def test_push_check_runs_each_check_in_a_rake_of_its_own
    pushing(check(true)) do
      starting(nil) do
        out, = run_task("push_check", "a..b")

        assert_equal "Gate\npush_check: every check passed\n", out
      end
    end

    assert_equal [[Dir.pwd, "a..b"]], @ranges
    assert_equal [[RbConfig.ruby, Gem.bin_path("rake", "rake"), "test:unit"]], @started
  end

  def test_push_check_fails_when_a_check_does
    pushing(check(false)) do
      starting(nil) { assert_equal "❌ push_check failed; each check that failed says why\n", abort_of("push_check", "a..b") }
    end
  end

  # Runs the block where the range +red_before_green_range+ gives is
  # "the..unpushed".
  def unpushed(&) = replacing(RakeFile::MAIN, :red_before_green_range, -> { "the..unpushed" }, &)

  def test_with_no_range_the_unpushed_commits_are_checked
    unpushed do
      pushing(check(true)) { starting(nil) { run_task("push_check") } }
      assert_equal "the..unpushed", @ranges.dig(0, 1)

      pushing(Linting.new([])) { run_task("rubocop:changed") }
      assert_equal "the..unpushed", @ranges.dig(0, 1)
    end
  end

  # What the commits change of the files RuboCop reads.
  Linting = Data.define(:linted)

  # Runs the block where this Ruby can fork, or can't, as +forks+ says.
  def forking(forks, &)
    replacing(Process, :respond_to?, -> (name, all = false) { (name == :fork) ? forks : Process.class.instance_method(:respond_to?).bind_call(Process, name, all) }, &)
  end

  # Runs the block while RuboCop in this process exits with +status+.
  def inspecting(status, &)
    inspected = @inspected = []
    cli = Object.new
    cli.define_singleton_method(:run) { |arguments| inspected << arguments; status }
    replacing(RuboCop::CLI, :new, -> { cli }, &)
  end

  def test_rubocop_has_nothing_to_read_when_no_file_for_it_changed
    pushing(Linting.new([])) do
      out, = run_task("rubocop:changed", "a..b")

      assert_equal "rubocop: no file for it\n", out
    end
  end

  def test_rubocop_reads_every_file_in_this_process_where_ruby_can_fork
    files = Array.new(RUBOCOP_FILES + 1) { |number| "#{number}.rb" }
    forking(true) { pushing(Linting.new(files)) { inspecting(0) { run_task("rubocop:changed", "a..b") } } }

    assert_equal [["--force-exclusion", *files]], @inspected
  end

  def test_rubocop_shares_a_long_list_among_processes_where_ruby_cannot_fork
    files = Array.new(RUBOCOP_FILES + 1) { |number| "#{number}.rb" }
    clean = Array.new(2) { |number| Ended.new("#{number} clean", Status.new(true)) }
    forking(false) do
      pushing(Linting.new(files)) do
        starting(*clean) do
          out, = run_task("rubocop:changed", "a..b")

          assert_equal "0 clean\n1 clean\n", out
        end
      end
    end

    rubocop = [RbConfig.ruby, Gem.bin_path("rubocop", "rubocop"), "--force-exclusion"]
    assert_equal [[*rubocop, *files.first(RUBOCOP_FILES)], [*rubocop, files.last]], @started
  end

  def test_rubocop_fails_when_it_finds_something
    pushing(Linting.new(%w[a.rb])) do
      inspecting(1) { assert_match(/\A❌ rubocop failed; /, abort_of("rubocop:changed", "a..b")) }
    end
  end

  def test_rubocop_fails_when_one_of_its_processes_does
    files = Array.new(RUBOCOP_FILES + 1) { |number| "#{number}.rb" }
    children = [true, false].map { |passed| Ended.new("read", Status.new(passed)) }
    forking(false) do
      pushing(Linting.new(files)) do
        starting(*children) { assert_match(/\A❌ rubocop failed; /, abort_of("rubocop:changed", "a..b")) }
      end
    end
  end
end
