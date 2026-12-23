# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"

# bin/retry, which CI's workflows download through, run with a sleep that
# records its argument and returns at once.
class RetryTest < Minitest::Test
  include TreeHelper

  SCRIPT = File.join(ROOT, "bin/retry")

  # A command that fails +failures+ times, with status 7, then succeeds,
  # recording the arguments of each run.
  def flaky(dir, failures)
    stub(dir, "flaky", <<~SH)
      echo "$*" >> "#{dir}/runs"
      [ "$(wc -l < "#{dir}/runs")" -gt #{failures} ] || exit 7
      echo done
    SH
  end

  def stub(dir, name, script)
    path = write(dir, "bin/#{name}", "#!/bin/sh\n#{script}")
    File.chmod(0o755, path)
    path
  end

  # Runs +arguments+ through bin/retry, and returns its standard output,
  # standard error, exit status, and the waits it asked sleep for.
  def retried(dir, *)
    stub(dir, "sleep", "echo \"$1\" >> \"#{dir}/waits\"\n")
    output, errors, status = Open3.capture3({ "PATH" => "#{dir}/bin:#{ENV.fetch('PATH')}" }, SCRIPT, *)
    waits = File.exist?("#{dir}/waits") ? File.readlines("#{dir}/waits", chomp: true).map(&:to_i) : []
    [output, errors, status.exitstatus, waits]
  end

  def test_a_command_that_succeeds_runs_once_with_its_arguments_as_given
    in_tree do |dir|
      output, errors, status, waits = retried(dir, flaky(dir, 0), "install", "two words")

      assert_equal ["done\n", "", 0, []], [output, errors, status, waits]
      assert_equal "install two words\n", File.read("#{dir}/runs")
    end
  end

  # A download server that fails for a few minutes fails no job.
  def test_a_command_that_fails_is_run_again_after_a_minute_and_then_after_three
    in_tree do |dir|
      output, errors, status, waits = retried(dir, flaky(dir, 2), "install")

      assert_equal ["done\n", 0, [60, 180]], [output, status, waits]
      assert_equal 2, errors.scan(/^::warning::.*flaky install failed with exit status 7; trying again/).size, errors
    end
  end

  def test_the_third_failure_fails_with_the_commands_status
    in_tree do |dir|
      _, _, status, waits = retried(dir, flaky(dir, 3), "install")

      assert_equal [7, [60, 180]], [status, waits]
      assert_equal 3, File.readlines("#{dir}/runs").size
    end
  end

  def test_no_command_is_a_usage_error
    in_tree do |dir|
      _, errors, status, = retried(dir)

      assert_equal 2, status
      assert_includes errors, "usage: bin/retry COMMAND"
    end
  end
end
