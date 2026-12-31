# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"

module Lota
  # What an app that checks itself (Lota::LoadCheck) tells its developer, and
  # a CI job that reads only its exit status. test/native/load_check_test.rb
  # checks whole games, each in a Ruby of its own.
  class LoadCheckReportTest < Minitest::Test
    # A Bundler whose Gemfile has the gem dice, which loads when the block
    # does.
    class Bundle
      Gem = Struct.new(:name, :groups, :should_include?)

      def initialize(&load)
        @load = load
      end

      def definition
        gems = [Gem.new("dice", [:default], true)]
        Struct.new(:dependencies, :requested_dependencies, :groups).new(gems, gems, [:default])
      end

      def require(*groups)
        @load&.call
        definition.dependencies.select { |gem| gem.groups.intersect?(groups) }
      end
    end

    def setup
      @environment = {}
    end

    # The exit status, standard output, and standard error of the check of an
    # app with the gems of +bundler+, whose game's code is the block.
    def check(bundler: Bundle.new, &)
      status = nil
      out, err = capture_io { status = LoadCheck.call(env: @environment, bundler:, &) }
      [status, out, err]
    end

    def test_an_app_whose_code_and_gems_load_ends_with_0_and_lists_its_gems
      assert_equal [0, "The game's code loads, and so do the app's gems: dice.\n", ""], check { nil }
    end

    # A require that main.rb lacks shows only while no gem is there yet.
    def test_the_games_code_loads_before_any_gem
      loaded = []
      check(bundler: Bundle.new { loaded << :gems }) { loaded << :game }

      assert_equal %i[game gems], loaded
    end

    # The variables and drivers are SDL's and OpenAL Soft's.
    def test_a_games_code_loads_with_no_display_or_sound_card_to_look_for
      seen = nil
      check { seen = @environment.dup }

      assert_equal({ "SDL_VIDEO_DRIVER" => "dummy", "ALSOFT_DRIVERS" => "null" }, seen)
    end

    def test_code_or_a_gem_that_does_not_load_ends_with_1_and_its_error
      code = check { raise "no dice" }
      gem = check(bundler: Bundle.new { raise LoadError, "no libdice" }) { nil }

      [[code, "no dice (RuntimeError)"], [gem, "no libdice (LoadError)"]].each do |(status, out, err), error|
        assert_equal [1, ""], [status, out]
        assert_match(/\AThe game's code or one of its gems doesn't load:\n.*#{Regexp.escape(error)}/, err)
        refute_includes err, "Lota.load"
      end
    end

    # Its images load in the app, whose window is open by then.
    def test_a_game_that_draws_too_early_for_the_check_reads_when_to_draw
      _, _, err = check { raise "love.graphics cannot function without a window!" }

      assert_match(/To check this game, make its images, .* in Lota\.load/, err)
    end

    # An app given what a CI job gives it, whose game's code doesn't load.
    # Played, the game would end with 7.
    class App < BootSequence
      def init = raise("no dice")

      private def play = 7
    end

    # The sharing guide has CI jobs that give an app --lota-check.
    def test_an_app_checks_itself_when_its_first_argument_asks
      was = ENV.to_h
      status = nil
      _, err = capture_io { status = App.new("games/dice", ["--lota-check"], fused: true).call }

      assert_equal 1, status
      assert_includes err, "The game's code or one of its gems doesn't load:\n"
    ensure
      ENV.replace(was)
    end
  end
end
