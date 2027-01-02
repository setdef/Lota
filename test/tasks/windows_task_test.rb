# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/windows_affected"

# The task of tasks/windows.rake, with stand-ins for the commits' changes.
class WindowsTaskTest < Minitest::Test
  include RakeFile

  rake_file "tasks/windows.rake"

  # Runs the block while every range's commits change "the changes", whose
  # verdict is "the verdict" and whose answer is the exit status +status+.
  def answering(status, &)
    asked = @asked = []
    replacing(WindowsAffected, :changes, -> (root, range) { asked << root << range; "the changes" }) do
      replacing(WindowsAffected, :verdict, -> (changes) { asked << changes; "the verdict" }) do
        replacing(WindowsAffected, :answer, -> (verdict, range) { asked << verdict << range; status }, &)
      end
    end
  end

  # The status that the task, given +arguments+, ends rake with.
  def status_of(*arguments)
    task = application["windows:affected"]
    assert_raises(SystemExit) { task.execute(Rake::TaskArguments.new(task.arg_names, arguments)) }.status
  end

  def test_it_exits_with_the_answer_about_the_commits_it_is_given
    [0, 1].each do |status|
      answering(status) { assert_equal status, status_of("a..b") }

      assert_equal [Dir.pwd, "a..b", "the changes", "the verdict", "a..b"], @asked
    end
  end

  def test_it_asks_about_the_unpushed_commits_unless_it_is_given_others
    answering(0) { status_of }

    assert_equal "origin/trunk..HEAD", @asked.last
  end

  def test_it_says_why_it_could_not_read_the_commits
    replacing(WindowsAffected, :changes, -> (*) { raise WindowsAffected::Failure, "why" }) do
      assert_equal "❌ why\n", abort_of("windows:affected", "a..b")
    end
  end
end
