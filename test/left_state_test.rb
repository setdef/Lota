# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"

# LeftState fails a test that leaves something behind for those after it.
# What of the engine it reads, test/native/left_state_test.rb checks.
class LeftStateTest < Minitest::Test
  VARIABLE = "LOTA_LEFT_STATE_TEST"

  # Tests for the tests here to run, which Minitest doesn't.
  class Leaver < Minitest::Test
    def test_leave = ENV[VARIABLE] = "a secret"

    def test_take_away = ENV.delete(VARIABLE)

    def test_take_path_away = ENV.delete("PATH")

    def test_put_back
      ENV[VARIABLE] = "a secret"
    ensure
      ENV.delete(VARIABLE)
    end

    def test_leave_and_skip
      ENV[VARIABLE] = "a secret"
      skip "skipped"
    end

    def test_leave_and_fail
      ENV[VARIABLE] = "a secret"
      flunk "failed"
    end
  end
  Minitest::Runnable.runnables.delete(Leaver)

  def teardown = ENV.delete(VARIABLE)

  private def run_leaver(name) = Leaver.new(name).run

  def test_a_test_that_leaves_a_variable_fails_and_says_which
    result = run_leaver("test_leave")

    refute_predicate result, :passed?
    assert_includes result.failure.message, %(ENV["#{VARIABLE}"] was "not there")
  end

  def test_a_variables_value_can_be_a_secret_so_it_isnt_printed
    refute_includes run_leaver("test_leave").failure.message, "a secret"
  end

  def test_a_test_that_puts_back_what_it_changes_passes
    assert_predicate run_leaver("test_put_back"), :passed?
  end

  def test_a_skip_doesnt_hide_what_a_test_left
    result = run_leaver("test_leave_and_skip")

    refute_predicate result, :skipped?
    assert_includes result.failure.message, VARIABLE
  end

  def test_a_test_that_fails_says_that_first
    assert_equal "failed", run_leaver("test_leave_and_fail").failure.message
  end

  def test_only_the_first_test_that_leaves_it_fails
    run_leaver("test_leave")

    assert_predicate run_leaver("test_leave"), :passed?
  end

  def test_a_test_may_put_back_what_another_left
    run_leaver("test_leave")

    assert_predicate run_leaver("test_take_away"), :passed?
  end

  def test_a_test_that_takes_a_variable_away_fails
    path = ENV.fetch("PATH")

    assert_match(/^ENV\["PATH"\] was a value of \d+ characters, and is "not there"$/, run_leaver("test_take_path_away").failure.message)
  ensure
    ENV["PATH"] = path
  end
end
