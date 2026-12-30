# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/version"
require "lota/no_game"

module Lota
  # What Lota::NoGame's screen says on each system.
  class NoGameTest < Minitest::Test
    def test_a_desktop_screen_says_to_drop_a_game_or_press_escape
      ["OS X", "Windows", "Linux"].each do |os|
        assert_equal "No game\n\nDrop a .lota file or a game's folder here to play it.\nPress Escape to quit.",
          NoGame.text(os), os
      end
    end

    def test_an_android_screen_says_to_open_or_share_a_lota
      assert_equal "No game\n\nOpen or share a .lota file to play it.", NoGame.text("Android")
    end

    # Lota has no app for iOS that opens a .lota.
    def test_an_ios_screen_says_only_that_there_is_no_game
      assert_equal "No game", NoGame.text("iOS")
    end
  end
end
