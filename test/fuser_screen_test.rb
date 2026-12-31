# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/fuser/screen"
require "rbconfig"

module Lota
  # The fuser's window makes each game dropped on it into an app in a
  # process of its own, and shows what came of it. Here a Ruby script stands
  # in for the fuser's program given --build, printing what it was given as
  # Lota::Fuser.main prints, so each test starts a real process and reads
  # what it printed.
  class FuserScreenTest < Minitest::Test
    # Prints the archive's path as an app's, what Fledge would say, and what
    # the fuser itself says in FUSER_SAYS, and exits with the status
    # FUSER_STATUS names.
    WORKER = <<~RUBY
      warn "fledge build: copying"
      puts ARGV.last.sub(/\\.lota\\z/, "-x86_64-linux.tar.gz")
      warn ENV["FUSER_SAYS"] if ENV["FUSER_SAYS"]
      exit Integer(ENV.fetch("FUSER_STATUS", "0"))
    RUBY

    def screen
      Fuser::Screen.new("/unused", command: [RbConfig.ruby, "-e", WORKER])
    end

    # Updates +screen+ until it is no longer making an app.
    def finish(screen)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30
      while screen.text.include?("Making ")
        flunk "the app was not made within 30 seconds" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        screen.update
        sleep 0.01
      end
    end

    def test_the_screen_asks_for_a_game_in_one_file
      assert_equal Fuser::Screen::WAITING, screen.text
    end

    def test_a_dropped_game_is_made_into_an_app_whose_paths_it_shows
      screen = self.screen

      screen.drop("games/Sample Game.lota")
      assert_equal "Making Sample Game.lota into an app...", screen.text
      finish(screen)

      assert_equal "Made Sample Game.lota into an app:\n#{File.expand_path('games/Sample Game-x86_64-linux.tar.gz')}",
        screen.text
    end

    def test_a_game_that_could_not_be_made_into_an_app_shows_why
      ENV.update("FUSER_STATUS" => "1", "FUSER_SAYS" => "lota fuser: fledge build failed")
      screen = self.screen
      screen.drop("Sample Game.lota")
      finish(screen)

      assert_equal "Could not make Sample Game.lota into an app:\nfledge build: copying\nlota fuser: fledge build failed", screen.text
    ensure
      %w[FUSER_STATUS FUSER_SAYS].each { |name| ENV.delete(name) }
    end

    # As when its conf.rb raised, which its players will see.
    def test_what_the_fuser_says_of_an_app_it_made_follows_its_paths
      ENV["FUSER_SAYS"] = "lota fuser: the game's conf.rb raised\ntwice"
      screen = self.screen
      screen.drop("Sample Game.lota")
      finish(screen)

      assert_equal ["lota fuser: the game's conf.rb raised", "twice"], screen.text.lines(chomp: true).last(2)
      refute_includes screen.text, "copying"
    ensure
      ENV.delete("FUSER_SAYS")
    end

    def test_games_dropped_while_another_is_made_are_made_after_it_in_turn
      screen = self.screen
      screen.drop("First.lota")
      screen.drop("Second.lota")
      screen.drop("Third.lota")

      assert_equal "Making First.lota into an app...\n\n2 more to make after it.", screen.text
      finish(screen)

      made = %w[First Second Third].map do |name|
        "Made #{name}.lota into an app:\n#{File.expand_path("#{name}-x86_64-linux.tar.gz")}"
      end
      assert_equal made.join("\n\n"), screen.text
    end

    def test_a_game_dropped_once_the_window_is_idle_again_starts_afresh
      screen = self.screen
      screen.drop("First.lota")
      finish(screen)
      screen.drop("Second.lota")

      assert_equal "Making Second.lota into an app...", screen.text
      finish(screen)

      assert_match(/\AMade Second.lota/, screen.text)
    end

    def test_updating_an_idle_screen_leaves_it_asking
      idle = screen
      asking = idle.text
      idle.update

      assert_equal asking, idle.text
    end

    # A windowed Ruby opens no console on Windows.
    def test_on_windows_the_apps_windowed_ruby_runs_it_again_where_there_is_one
      Dir.mktmpdir do |bindir|
        windowed = File.join(bindir, "rubyw.exe")

        assert_equal RbConfig.ruby, screen.__send__(:ruby, windows: true, bindir:)
        File.write(windowed, "")

        assert_equal windowed, screen.__send__(:ruby, windows: true, bindir:)
        assert_equal RbConfig.ruby, screen.__send__(:ruby, windows: false, bindir:)
      end
    end
  end
end
