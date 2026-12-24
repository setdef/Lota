# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "flash_blip_game"

# FLASH-BLIP (flash_blip_game.rb) everywhere else a player goes: its local
# and global hi scores, options, about, help, the level selector, arcade
# mode, its pause menu, a level completed, and a game over.
class FlashBlipMenusTest < Minitest::Test
  include FlashBlipGame

  # SDL's scancodes (SDL_scancode.h).
  C = 6
  R = 21
  RETURN = 40
  ESCAPE = 41
  SPACE = 44
  RIGHT = 79
  LEFT = 80
  DOWN = 81
  UP = 82

  # +key+, pressed for one frame in each of +frames+.
  def self.tap(key, *frames)
    frames.map { |frame| [key, frame..frame] }
  end
  private_class_method :tap

  # At 30 frames a second, the longest time step the game takes
  # (main.lua:436), so its timers take the fewest frames. Return picks a
  # menu item and Escape goes back (input.lua:92-236). The blips, and the
  # frame the last one hits an obstacle, were found by playing the levels,
  # whose random numbers are seeded with their own numbers
  # (level_data.lua), so they are the same in every run on a screen of
  # DESKTOP's size, and on no other can they be counted on (SCRIPT).
  PRESSES = [
    # HI SCORES, the third item.
    *tap(DOWN, 6, 9),
    *tap(RETURN, 12),
    # OPTIONS: the music's volume down twice and the music off, the sound
    # effects' volume down and up, and the effects off and on, then glow
    # off, and blur off and on.
    *tap(DOWN, 46),
    *tap(RETURN, 49),
    *tap(LEFT, 54, 57),
    *tap(RETURN, 60),
    *tap(DOWN, 63),
    *tap(LEFT, 66),
    *tap(RIGHT, 69),
    *tap(RETURN, 72, 75),
    *tap(DOWN, 78),
    *tap(RETURN, 81),
    *tap(DOWN, 84),
    *tap(RETURN, 87, 90),
    *tap(ESCAPE, 108),
    # ABOUT.
    *tap(DOWN, 111),
    *tap(RETURN, 114),
    # HELP, scrolled down and up.
    *tap(DOWN, 127),
    *tap(RETURN, 130),
    *tap(DOWN, 134, 136, 138, 140, 142, 144),
    *tap(UP, 148),
    *tap(ESCAPE, 152),
    # ARCADE MODE, the second item: the level selector, back, again, and
    # level 1.
    *tap(UP, 154, 156, 158, 160),
    *tap(RETURN, 163),
    *tap(ESCAPE, 174),
    *tap(RETURN, 178, 182),
    # Level 1: a blip and a ping, then the pause menu: OPTIONS, HELP,
    # RESUME, and RESTART.
    *tap(SPACE, 214),
    *tap(C, 232),
    *tap(ESCAPE, 262),
    *tap(DOWN, 265, 267),
    *tap(RETURN, 270),
    *tap(ESCAPE, 275),
    *tap(DOWN, 278),
    *tap(RETURN, 281),
    *tap(ESCAPE, 286),
    *tap(UP, 288, 290, 292),
    *tap(RETURN, 295),
    *tap(ESCAPE, 299),
    *tap(DOWN, 302),
    *tap(RETURN, 305),
    # The level's five blips, which complete it.
    *tap(SPACE, 336, 344, 371, 401, 440),
    # Back to the level selector, with level 2 unlocked, and into level 2.
    *tap(SPACE, 545),
    *tap(UP, 550),
    *tap(RETURN, 562),
    # A blip into an obstacle, the game over screen, and a restart.
    *tap(SPACE, 636),
    *tap(R, 708),
    # QUIT TO MENU from the pause menu, then HI SCORES, now with a score.
    *tap(ESCAPE, 718),
    *tap(DOWN, 721, 723, 725),
    *tap(RETURN, 728),
    *tap(DOWN, 734),
    *tap(RETURN, 737),
    *tap(ESCAPE, 746),
  ].freeze

  # The pointer: out of the way at the top of the window, except where it
  # hovers over a control and clicks it. The window's size follows the
  # screen's, DESKTOP (SCRIPT), so the positions are shares of its sides.
  MOVES = [
    [1, "50%", "2%"],
    # HI SCORES: the arrow to the global scores, the arrow back, and the
    # arrow that returns to the menu.
    [18, "97%", "50%"],
    [28, "5%", "50%"],
    [36, "10%", "93%"],
    [44, "50%", "2%"],
    # OPTIONS: MUSIC, which turns the music on again.
    [93, "50%", "36%"],
    [99, "50%", "2%"],
    # ABOUT: the arrow that returns.
    [118, "16%", "89.5%"],
    [125, "50%", "2%"],
    # The level selector: its arrow.
    [167, "5%", "92%"],
    [171, "50%", "2%"],
  ].freeze
  CLICKS = [22, 32, 40, 95, 122].map { |frame| [1, frame..frame] }.freeze

  # The screen the game is told it has, whatever the computer's is: its
  # window, four times the game's 120 by 160 (main.lua:200-207), fits one
  # 768 pixels high. The window's size changes how a level goes, since the
  # background's stars draw from the generator the level does, and draw less
  # often in a taller window (parallax.lua:81-92).
  DESKTOP = [1024, 768].freeze

  SCRIPT = Parity::Script.new(frames: 752, fps: 30, holds: [], presses: PRESSES, moves: MOVES, clicks: CLICKS,
    desktop: DESKTOP)

  # The screen the game is on: the level, "paused", the game's state, and
  # which hi scores.
  WATCH = '[Main.current_level_data&.id, ("paused" if GameState.is_paused), GameState.current, ' \
    '(HiScores.instance_variable_get(:@view_mode) if GameState.is("hi_scores"))].compact.join(" ")'

  # Each screen the script shows, with how many frames in a row.
  SCREENS = [
    ["attract", 11],
    ["hi_scores local", 10],
    ["hi_scores global", 10],
    ["hi_scores local", 8],
    ["attract", 9],
    ["options", 59],
    ["attract", 6],
    ["about", 8],
    ["attract", 8],
    ["help", 22],
    ["attract", 11],
    ["levels", 11],
    ["attract", 4],
    ["levels", 4],
    ["01 playing", 80],
    ["01 paused playing", 8],
    ["01 paused options", 5],
    ["01 paused playing", 6],
    ["01 paused help", 5],
    ["01 paused playing", 9],
    ["01 playing", 4],
    ["01 paused playing", 6],
    ["01 playing", 138],
    ["01 levelCompleted", 102],
    ["01 levels", 17],
    ["02 playing", 74],
    ["02 gameOver", 72],
    ["02 playing", 10],
    ["02 paused playing", 10],
    ["attract", 9],
    ["hi_scores local", 9],
    ["attract", 7],
  ].freeze

  def test_love_plays_every_frame
    assert_predicate love.output.status, :success?, love.output.text
    assert_equal SCRIPT.frames, love.frames.size
  end

  def test_the_translation_matches_love_frame_by_frame
    assert_frames_match_and_print_alike
  end

  def test_the_frames_compared_are_of_every_screen
    assert_predicate lota.output.status, :success?, lota.output.text
    assert_equal SCREENS, lota.watched
  end

  def test_the_translation_mixes_what_love_mixes
    assert_mixes_match
  end

  # The options the script changed, and the levels' progress and scores.
  def test_the_translation_saves_what_love_saves
    assert_predicate lota.output.status, :success?, lota.output.text
    %w[settings_config.txt player_progress_v2.txt].each do |name|
      assert_equal saved(love, TestHome::LOVE_FOLDER, name), saved(lota, TestHome::LOTA_FOLDER, name), name
    end
  end
end
