# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/test_files"
require "rake"

# A test task's run is a process of its own, and when a signal ends it,
# as the kernel's out-of-memory killer ends a process, the task's failure
# names the signal, which is the one fact left to tell why the run's
# output stopped. A run that ends before its tests do fails, whatever its
# status.
class TestFilesRunTest < Minitest::Test
  include TreeHelper

  # Runs a test task over one test file that holds +test+, and returns what
  # its process printed.
  def run_task(test)
    previous = Rake.application
    Rake.application = Rake::Application.new
    TestFiles::Task.create(:probe) { |t| t.test_globs = %w[test/*_test.rb] }
    outer = ENV.delete("TEST")
    in_tree do |root|
      write(root, "test/probe_test.rb", test)
      Dir.chdir(root) { capture_subprocess_io { Rake::Task[:probe].invoke }.join }
    end
  ensure
    ENV["TEST"] = outer
    Rake.application = previous
  end

  def failure_of(test) = assert_raises(RuntimeError) { run_task(test) }.message

  # A test file whose one test does +body+.
  def one_test(body) = "class EndsTest < Minitest::Test\n  def test_it = #{body}\nend\n"

  def test_a_run_a_signal_ends_names_the_signal
    skip "Windows ends a process with no signal" if Gem.win_platform?

    assert_match(/\ACommand was ended by SIGKILL \(signal 9\): \[.* -e .*probe_test\.rb.*\]\z/,
      failure_of("Process.kill(:KILL, Process.pid)\n"))
  end

  def test_a_task_passes_when_its_tests_run_to_their_end
    assert_includes run_task(one_test("pass")), "1 runs, 1 assertions, 0 failures"
  end

  def test_a_task_fails_when_its_process_exits_with_status_0_before_its_tests_end
    assert_includes failure_of(one_test("exit!(0)")), "Command exited with status 0 before its tests ended"
  end
end
