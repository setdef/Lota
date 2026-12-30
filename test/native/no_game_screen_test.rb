# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../replaced_method"

module Lota
  # How the no-game screen answers the player, and the settings it asks for,
  # as nogame.lua's do. That it shows, and starts what is dropped on it, is
  # test/native/no_game_run_test.rb's to prove.
  class NoGameScreenTest < Minitest::Test
    include ReplacedMethod

    # Runs the block and returns how many times the screen asked to quit.
    def quits(&)
      asked = 0
      replacing(Lota::Event, :quit, -> (*) { asked += 1 }, &)
      asked
    end

    def test_escape_quits_and_other_keys_do_not
      assert_equal(1, quits { NoGame.keypressed(:escape) })
      assert_equal(0, quits { NoGame.keypressed(:a) })
    end

    # A double tap asks before it quits; a click, or one tap, does nothing.
    def test_a_double_tap_quits_once_the_player_agrees
      { 1 => 1, 2 => 0 }.each do |pressed, expected|
        replacing(Lota::Window, :show_message_box, -> (*) { pressed }) do
          assert_equal(expected, quits { NoGame.mousepressed(0, 0, 1, true, 2) })
          assert_equal(0, quits { NoGame.mousepressed(0, 0, 1, true, 1) })
          assert_equal(0, quits { NoGame.mousepressed(0, 0, 1, false, 2) })
        end
      end
    end

    def settings_of(os)
      settings = Lota::Settings.new
      replacing(Lota::System, :os, -> { os }) { NoGame.conf(settings) }
      settings
    end

    def test_the_screens_window_is_borderless_on_ios_alone
      assert settings_of("iOS").window.borderless
      refute settings_of("Linux").window.borderless
      assert settings_of("Linux").window.resizable
    end

    # A setting the screen cannot write to, as LÖVE's t.window = false, stays.
    def test_settings_turned_off_stay_off
      settings = Lota::Settings.new
      settings.graphics = nil
      settings.window = nil

      NoGame.conf(settings)

      assert_nil settings.window
      assert_nil settings.graphics
    end
  end
end
