# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
require_relative "replaced_method"

module Lota
  # BootSequence plays a game as boot.lua's root function does (boot.lua:483-530):
  # frame after frame, until one returns a value, with what a game raises
  # handed to its error handler. test/native/lota_run_test.rb plays whole
  # games in programs of their own; these games open nothing.
  class BootPlayTest < Minitest::Test
    include CallbackHelper
    include ReplacedMethod

    # A BootSequence whose game has no conf.rb, no main.rb, and no engine. Each of
    # +boots+ and +starts+ is what those steps do.
    class Game < BootSequence
      def initialize(arguments = [], boots: -> {}, starts: -> {})
        super("games/pong", arguments)
        @boots = boots
        @starts = starts
      end

      private def boot = @boots.call
      private def init_game = @starts.call
    end

    def setup
      super
      @given = [Callbacks.parsed_game_arguments, Callbacks.raw_game_arguments]
      @said = nil
    end

    def teardown
      Callbacks.parsed_game_arguments, Callbacks.raw_game_arguments = @given
      super
    end

    # The game's exit status, once Lota.run has given it +frame+.
    def status_of(game = Game.new, &frame)
      define_callback(:run) { frame }
      @said, = capture_io { @status = game.call }
      @status
    end

    # Runs the block with the callbacks +names+ gone from Lota, as undef takes
    # them away, those that Lota includes among them.
    def without(*names)
      names.each { |name| Lota.singleton_class.undef_method(name) }
      yield
    ensure
      names.each { |name| define_callback(name) { |_| nil } and Lota.singleton_class.remove_method(name) }
    end

    def test_a_game_runs_frame_after_frame_until_one_returns_its_status
      frames = 0

      assert_equal 7, status_of { ((frames += 1) == 3) ? 7 : nil }
      assert_equal 3, frames
    end

    # love.cpp, runlove: a number, or text that reads as one, and 0 for
    # anything else.
    def test_the_status_is_the_first_result_read_as_a_number
      { 2.9 => 2, "4" => 4, "won" => 0, true => 0, [5, "saved"] => 5 }.each do |result, status|
        assert_equal status, status_of { result }, result.inspect
      end
    end

    # callbacks.lua's love.run may return nothing.
    def test_a_game_that_has_no_frame_ends_with_1
      assert_equal 1, status_of
    end

    def test_a_run_finds_the_arguments_the_game_was_given_and_cannot_change_them
      status_of(Game.new(["level2"])) { 0 }

      assert_equal ["level2"], Callbacks.parsed_game_arguments
      assert_equal %w[games/pong level2], Callbacks.raw_game_arguments
      assert_predicate Callbacks.parsed_game_arguments, :frozen?
      assert_predicate Callbacks.raw_game_arguments, :frozen?
    end

    def test_an_error_in_booting_is_printed_and_ends_the_game_with_1
      define_callback(:errorhandler) { |_| flunk "the game isn't there yet to handle it" }

      assert_equal 1, status_of(Game.new(boots: -> { raise "no screen" })) { flunk "it ran" }
      assert_includes @said, "no screen (RuntimeError)"
    end

    # What the handler returns is the frame that runs next.
    def test_an_error_in_starting_in_run_or_in_a_frame_goes_to_the_games_error_handler
      handled = []
      define_callback(:errorhandler) { |error| handled << error.message and -> { 9 } }

      assert_equal 9, status_of(Game.new(starts: -> { raise "no level" })) { flunk "it ran" }
      assert_equal 9, status_of { raise "fell" }
      define_callback(:run) { raise "no run" }

      assert_equal 9, Game.new.call
      assert_equal ["no level", "fell", "no run"], handled
    end

    # LÖVE before 11.0 named it love.errhand, and boot.lua still asks for it.
    def test_a_game_without_errorhandler_has_errhand_handle_its_errors
      define_callback(:errhand) { |error| -> { error.message.size } }

      assert_equal 4, without(:errorhandler) { status_of { raise "four" } }
    end

    def test_an_error_that_nothing_handles_is_printed_and_ends_the_game_with_1
      assert_equal 1, without(:errorhandler, :errhand) { status_of { raise "fell" } }
      assert_includes @said, "fell (RuntimeError)"
    end

    def test_an_error_in_the_error_handler_is_printed_and_ends_the_game_with_1
      calls = 0
      define_callback(:errorhandler) { |_| (calls += 1) and raise "no font" }

      assert_equal 1, status_of { raise "fell" }
      assert_equal 1, calls
      assert_includes @said, "no font (RuntimeError)"
      refute_includes @said, "fell"
    end

    # The handler takes the errors of the frame it returned, too.
    def test_an_error_after_a_handled_one_goes_to_the_handler_again
      handled = []
      define_callback(:errorhandler) do |error|
        handled << error.message
        (handled.size == 1) ? -> { raise "again" } : -> { 6 }
      end

      assert_equal 6, status_of { raise "fell" }
      assert_equal %w[fell again], handled
    end

    def test_a_restart_ends_with_0_and_keeps_its_value_for_the_next_run
      define_callback(:run) { -> { ["restart", { "level" => 2.0 }] } }

      assert_equal 0, Game.new.__send__(:play)
      assert_equal [{ "level" => 2.0 }], Restart.instance_variable_get(:@kept)
    ensure
      Restart.instance_variable_set(:@kept, nil)
    end

    # boot.lua:512-515: love.event._setDefaultModalDrawCallback gets each
    # frame that love.run or the error handler returned, once, and none
    # once the game ends.
    def test_each_frame_is_what_draws_while_the_system_holds_the_window
      set = []
      calls = 0
      define_callback(:errorhandler) { |_| -> { 3 } }
      frame = -> { ((calls += 1) == 3) ? raise("fell") : nil }
      replacing(Native::Event, :open?, -> { true }) do
        replacing(Native::Event, :set_default_modal_draw_callback, -> (callback) { set << callback }) do
          assert_equal 3, status_of(&frame)
        end
      end

      first, handlers, last = set

      assert_equal [3, nil], [set.size, last]
      calls = 0
      assert_equal Variant.results(nil), first.call
      assert_equal 1, calls
      assert_equal Variant.results(3), handlers.call
    end

    # What a frame's collected objects held is released between frames.
    def test_the_release_queue_is_drained_after_each_frame
      drained = 0
      frames = [nil, 5]
      replacing(Native, :drain_release_queue, -> { drained += 1 }) { status_of { frames.shift } }

      assert_equal 3, drained, "after the start and after each of two frames"
    end

    # A BootSequence that records what each run would play.
    class Runs < BootSequence
      def runs = @runs ||= []

      private def play
        runs << [directory, @arguments, code_directory]
        0
      end
    end

    # LÖVE's main runs runlove again with the program's own arguments, after
    # it took away what the game in the folder left (src/love.cpp).
    def test_each_run_starts_from_the_arguments_and_from_the_game_dropped_on_it
      game = Runs.new("games/chess", ["level2"])
      chess, pong = File.expand_path("games/chess"), File.expand_path("games/pong")
      values = [{ "_noGameRestartInfo" => { "gamepath" => "games/pong" } }, nil]
      left = nil
      again = -> (folder, &run) do
        run.call
        left = folder.call
        game.instance_variable_set(:@code_directory, "where the last run unpacked")
        run.call
      end

      replacing(Restart, :in_process, again) do
        replacing(Lota, :restart, -> { values.shift }) { assert_equal 0, game.call }
      end

      assert_equal pong, left
      assert_equal [[pong, %w[games/chess level2], pong], [chess, %w[level2], chess]], game.runs
    end

    # love.cpp's main never ends an app on iOS.
    def test_on_ios_a_game_that_quits_starts_again
      define_callback(:run) { -> { [3, "scores"] } }
      out, = capture_io { replacing(Native::System, :os, -> { "iOS" }) { assert_equal 3, Game.new.__send__(:play) } }

      assert_equal "Lota: the game quit with status 3, so it starts again, as a LÖVE game does on iOS.\n", out
      assert_equal ["scores"], Restart.instance_variable_get(:@kept)
    ensure
      Restart.instance_variable_set(:@kept, nil)
    end
  end
end
