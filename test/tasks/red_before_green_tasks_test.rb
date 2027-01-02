# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/checkout_apart"
require_relative "../../tasks/jobs"
require_relative "../../tasks/red_before_green"
require_relative "../../tasks/test_suites"

# The tasks of tasks/red_before_green.rake, with a stand-in for the check of
# the commits.
class RedBeforeGreenTasksTest < Minitest::Test
  include RakeFile

  rake_file "tasks/red_before_green.rake"

  Report = Data.define(:passed?)

  PASSED = "red_before_green: every test checked was seen failing first\n"

  # Runs the block while the check of a range finds +reports+, and git says
  # that +unpushed+ are the commits trunk lacks.
  def checking(*reports, unpushed: "", found: true, &)
    asked = @asked = []
    checker = Object.new
    checker.define_singleton_method(:check_range) { |range| asked << range; reports }
    status = Data.define(:success?).new(found)
    replacing(Open3, :capture2e, -> (*) { [unpushed, status] }) do
      replacing(Jobs, :count, -> { 3 }) do
        replacing(RedBeforeGreen, :new, -> (**options) { asked << options; checker }, &)
      end
    end
  end

  def test_red_before_green_checks_every_suite_and_builds_each_parents_code
    checking(Report.new(true)) do
      out, = run_task("red_before_green", "a..b")

      assert_equal PASSED, out
    end

    assert_equal [
      {
            root: Dir.pwd,
            suites: TEST_SUITES.fetch(:ruby) + PARITY_UNITS,
            compile: %w[bundle exec rake compile],
          },
      "a..b",
], @asked
  end

  def test_unit_checks_the_unit_tests_alone_and_builds_nothing
    checking(Report.new(true)) { run_task("red_before_green:unit", "a..b") }
    options = @asked.first

    assert_equal UNIT_TESTS, options.fetch(:suites)
    assert_nil options.fetch(:compile)
    assert_equal UNIT_PRELUDE, options.fetch(:prelude)
    assert_equal 3, options.fetch(:jobs)
    assert_equal "a..b", @asked.last
  end

  def test_a_commit_that_fails_the_check_fails_the_task
    checking(Report.new(false), Report.new(true), Report.new(false)) do
      assert_match(/\Ared_before_green: 2 commit\(s\) add or change a test that passes/, abort_of("red_before_green", "a..b"))
    end
  end

  def test_with_no_range_the_unpushed_commits_are_checked
    checking(unpushed: "abc123\n") do
      run_task("red_before_green")
      run_task("red_before_green:unit")
    end

    assert_equal %w[origin/trunk..HEAD origin/trunk..HEAD], @asked.grep(String)
  end

  def test_with_no_range_and_nothing_unpushed_the_last_commit_is_checked
    checking { run_task("red_before_green") }

    assert_equal "HEAD^..HEAD", @asked.last
  end

  def test_with_no_range_in_a_clone_without_origins_trunk_the_last_commit_is_checked
    checking(unpushed: "fatal: bad revision\n", found: false) { run_task("red_before_green") }

    assert_equal "HEAD^..HEAD", @asked.last
  end

  # Runs the block while the checkout apart is "the/checkout", and a command
  # in it ends well or not, as +passes+ says.
  def apart(passes:, &)
    ran = @ran = []
    checkout = Object.new
    def checkout.open = yield("the/checkout", { "A" => "1" })
    replacing(CheckoutApart, :new, -> (root) { ran << root; checkout }) do
      replacing(RakeFile::MAIN, :system, -> (*command, **options) { ran << [command, options]; passes }, &)
    end
  end

  def test_apart_runs_the_unit_check_in_a_checkout_of_its_own
    apart(passes: true) { run_task("red_before_green:apart", "a..b") }

    assert_equal [
      Dir.pwd,
      [
        [{ "A" => "1" }, "bundle", "exec", "rake", "red_before_green:unit[a..b]"],
        { chdir: "the/checkout", unsetenv_others: true },
          ],
], @ran
  end

  def test_apart_takes_the_unpushed_commits_too
    checking(unpushed: "abc123\n") { apart(passes: true) { run_task("red_before_green:apart") } }

    assert_equal "red_before_green:unit[origin/trunk..HEAD]", @ran.last.first.last
  end

  def test_apart_fails_when_the_check_there_does
    apart(passes: false) { assert_equal "❌ red_before_green:unit failed\n", abort_of("red_before_green:apart", "a..b") }
  end
end
