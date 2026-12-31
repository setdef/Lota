# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/test_pool"
require "stringio"

# TestPool's processes, as real ones, over small test files.
class TestPoolRunTest < Minitest::Test
  include TreeHelper

  HEAD = %(require "minitest/autorun"\n)

  # Writes +files+, runs them in a pool, and yields whether they
  # passed and what it said.
  def pool(files, slices: {}, workers: 1, **)
    in_tree do |root|
      write(root, "test/test_slice.rb", File.read(File.join(ROOT, "test/test_slice.rb")))
      files.each { |name, body| write(root, "test/#{name}_test.rb", HEAD + body) }
      out = StringIO.new
      Dir.chdir(root) do
        parts = TestPool.parts(files.keys.map { |name| "test/#{name}_test.rb" }, slices:, workers:)
        result = TestPool.new(parts:, workers:, out:, **).run
        yield result, out.string
      end
    end
  end

  # Each test waits for the file the other writes, so neither passes unless
  # both run at once.
  def test_files_run_at_once
    meet = lambda do |mine, theirs|
      <<~RUBY
        class Meet#{mine.upcase}Test < Minitest::Test
          def test_the_other_runs_too
            File.write("#{mine}", "")
            600.times { File.exist?("#{theirs}") ? break : sleep(0.1) }
            assert_path_exists "#{theirs}"
          end
        end
      RUBY
    end

    pool({ "a" => meet.call("a", "b"), "b" => meet.call("b", "a") }, workers: 2) do |result, out|
      assert_same true, result, out
      assert_match(/2 of 2 test processes passed, 2 at a time/, out)
    end
  end

  def test_a_file_that_fails_shows_what_it_printed_and_the_rest_still_run
    fails = "class FailsTest < Minitest::Test\n  def test_it = flunk('the reason')\nend\n"
    passes = "class PassesTest < Minitest::Test\n  def test_it = File.write('ran', '')\nend\n"

    pool({ "fails" => fails, "passes" => passes }, workers: 1) do |result, out|
      assert_same false, result
      assert_includes out, "test:at_once: test/fails_test.rb failed in"
      assert_includes out, "the reason"
      assert_includes out, "1 of 2 test processes passed"
      assert_includes out, "test:at_once: failed: test/fails_test.rb\n"
      assert_path_exists "ran"
    end
  end

  def test_each_line_starts_with_the_name_of_the_task_that_runs_the_pool
    pool({ "quiet" => "" }, name: "test:smoke") do |_result, out|
      assert_includes out, "test:smoke: 1 of 1 test processes passed"
    end
  end

  def test_a_process_that_is_killed_shows_which_test_was_running
    killed = "class KilledTest < Minitest::Test\n  def test_it = Process.kill(:KILL, Process.pid)\nend\n"

    pool({ "killed" => killed }) do |result, out|
      assert_same false, result
      assert_match(%r{test/killed_test\.rb failed in .*(SIGKILL|before its tests ended).*KilledTest#test_it = *$}m, out)
    end
  end

  # Ruby's kill on Windows ends a process with status 0, as exit! does
  # anywhere.
  def test_a_process_that_exits_with_status_0_before_its_tests_end_fails
    exits = "class ExitsTest < Minitest::Test\n  def test_it = exit!(0)\nend\n"

    pool({ "exits" => exits }) do |result, out|
      assert_same false, result
      assert_match(%r{test/exits_test\.rb failed in .*exit 0, before its tests ended.*ExitsTest#test_it = *$}m, out)
    end
  end

  def test_the_slices_of_a_file_run_each_test_once
    body = <<~RUBY
      class SlicedTest < Minitest::Test
        %w[a b c d e].each { |name| define_method("test_\#{name}") { File.write(name, Process.pid.to_s, mode: "a") } }
      end
    RUBY

    pool({ "sliced" => body }, slices: { "test/sliced_test.rb" => 2 }, workers: 2) do |result, out|
      assert_same true, result, out
      pids = %w[a b c d e].map { |name| File.read(name) }

      assert_equal [pids[0]] * 3, pids.values_at(0, 2, 4)
      assert_equal [pids[1]] * 2, pids.values_at(1, 3)
      refute_equal pids[0], pids[1]
    end
  end

  def test_each_worker_has_a_display_and_a_desktop_input_lock_of_its_own
    body = <<~RUBY
      class DisplayTest < Minitest::Test
        def test_it = File.write("seen", ENV.values_at("DISPLAY", "DESKTOP_INPUT_LOCK").join(" "))
      end
    RUBY

    pool({ "display" => body }, workers: 1, displays: %w[:300]) do |result, out|
      assert_same true, result, out
      assert_match(/\A:300 .*desktop-input-0\.lock\z/, File.read("seen"))
    end
  end
end
