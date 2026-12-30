# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../callback_helper"
require_relative "../replaced_method"

module Lota
  # Lota.run, translated from love.run
  # (vendor/love/src/modules/love/callbacks.lua:168-206), run a frame at a
  # time in this process's window: load once, then each frame handles the
  # queued events, updates, and draws, and a quit event ends the game
  # unless the quit callback cancels it.
  class RunLoopTest < Minitest::Test
    include CallbackHelper
    include ReplacedMethod

    def setup
      super
      EngineHelper.open_window
      @calls = []
    end

    def record(name, &body)
      calls = @calls
      define_callback(name) do |*arguments|
        calls << name
        body&.call(*arguments)
      end
    end

    def test_run_calls_load_with_the_game_arguments_and_returns_the_frame
      saved = [Callbacks.parsed_game_arguments, Callbacks.raw_game_arguments]
      Callbacks.parsed_game_arguments = ["2"]
      Callbacks.raw_game_arguments = ["game", "2"]
      received = nil
      define_callback(:load) { |arguments, raw_arguments| received = [arguments, raw_arguments] }

      frame = Lota.run

      assert_equal [["2"], ["game", "2"]], received
      assert_predicate frame, :lambda?
    ensure
      Callbacks.parsed_game_arguments, Callbacks.raw_game_arguments = saved
    end

    def test_a_frame_updates_then_draws_and_returns_nil
      record(:update)
      record(:draw)

      assert_nil Lota.run.call
      assert_equal %i[update draw], @calls
    end

    def test_update_receives_the_seconds_since_the_last_step
      received = nil
      define_callback(:update) { |dt| received = dt }

      Lota.run.call

      assert_instance_of Float, received
      assert_operator received, :>=, 0
    end

    # The status is an Integer, as love.cpp holds it (rule 14 of
    # doc/contributors/design/translation.md).
    def test_a_quit_event_ends_the_game_with_its_status
      record(:update)
      Lota::Event.quit(3)

      status = Lota.run.call

      assert_equal 3, status
      assert_instance_of Integer, status
      assert_empty @calls, "a frame that quits does not update"
    end

    # callbacks.lua:182: love.run returns "restart" and the value after it,
    # which love.cpp reads (runlove, lines 275-290). A frame returns two
    # results as an Array (rule 4).
    def test_a_restart_ends_the_game_with_restart_and_the_value_after_it
      Lota::Event.restart("level 2", "ignored")

      assert_equal ["restart", "level 2"], Lota.run.call

      Lota::Event.restart

      assert_equal ["restart", nil], Lota.run.call
    end

    # love.event.quit("restart", value) queues what love.event.restart does.
    def test_a_quit_that_says_restart_is_a_restart
      Lota::Event.quit(:restart, "level 2")

      assert_equal ["restart", "level 2"], Lota.run.call
    end

    # callbacks.lua:182, return a or 0, b: love.run returns a quit's second
    # value beside its status, which love.cpp passes to the run that follows.
    def test_a_quit_with_a_second_value_returns_it_beside_the_status
      Lota::Event.quit(2, "level 2")

      assert_equal [2, "level 2"], Lota.run.call

      Lota::Event.quit(nil, false)

      assert_equal [0, false], Lota.run.call
    end

    # callbacks.lua:181: a true third value ends the game without love.quit.
    def test_a_quit_whose_third_value_is_true_skips_the_quit_callback
      record(:quit) { true }
      Lota::Event.quit(2, nil, true)

      assert_equal 2, Lota.run.call
      assert_empty @calls
    end

    def test_a_quit_event_without_a_status_ends_with_0
      Lota::Event.quit

      assert_equal 0, Lota.run.call
    end

    def test_the_quit_callback_runs_before_the_game_ends
      record(:quit) { nil }
      Lota::Event.quit(1)

      assert_equal 1, Lota.run.call
      assert_equal [:quit], @calls
    end

    def test_a_truthy_quit_callback_cancels_quitting_and_the_frame_goes_on
      record(:quit) { true }
      record(:update)
      record(:draw)
      Lota::Event.quit(1)

      assert_nil Lota.run.call
      assert_equal %i[quit update draw], @calls
    end

    def test_events_are_handled_before_update
      record(:quit) { :cancel }
      record(:update)
      frame = Lota.run
      frame.call
      @calls.clear

      Lota::Event.quit
      frame.call

      assert_equal %i[quit update], @calls
    end

    # With the event module turned off, a frame updates and draws and reads
    # no event.
    def test_a_frame_without_the_event_module_leaves_the_queue_alone
      record(:update)
      frame = Lota.run
      Lota::Event.quit(3)

      replacing(Native::Event, :open?, -> { false }) { assert_nil frame.call }
      assert_equal [:update], @calls
    ensure
      Lota::Event.clear
    end
  end
end
