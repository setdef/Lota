# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "flash_blip_game"

# FLASH-BLIP (flash_blip_game.rb) in its attract mode, in which it plays
# itself under its menu, and then in ENDLESS MODE until the player loses.
class FlashBlipTest < Minitest::Test
  include FlashBlipGame

  # The game's progress file (player_progress.lua).
  PROGRESS = "player_progress_v2.txt"

  # SDL's scancodes for Return and the space bar (SDL_scancode.h).
  RETURN = 40
  SPACE = 44

  # At 60 frames a second, the game plays itself under its menu until
  # Return, in frame 300, starts ENDLESS MODE, the first item, with LÖVE's
  # generator seeded from the clock (input.lua:100-107). The game ignores
  # input for its first second (main.lua:146-150), then the player blips
  # with the space bar every 40 frames from frame 400, until an obstacle
  # ends the game, whose score is a new high score, which the game saves
  # (main.lua:257-264, player_progress.lua). The harness quits after frame
  # 900.
  SCRIPT = Parity::Script.new(frames: 900, fps: 60, holds: [], presses: [
    [RETURN, 300..300],
    *Array.new(10) { |press| [SPACE, (400 + (40 * press))..(400 + (40 * press))] },
  ])

  def test_love_warns_of_the_version_and_of_deprecated_names_then_plays_every_frame
    assert_predicate love.output.status, :success?, love.output.text
    assert_equal "Warning: Using deprecated field t.gammacorrect in Lota.conf (replaced by t.graphics.gammacorrect)\n" \
      "This game indicates it was made for version '11.5' of LOVE.\n" \
      "It may not be compatible with the running version (12.0).\n" \
      "Warning: Using deprecated field window.display (replaced by displayindex field)\n" \
      "Warning: Using deprecated field window.highdpi (replaced by t.highdpi in Lota.conf)\n" \
      "Warning: Using deprecated texture2D() or texture3D() or textureCube() function calls in shader code " \
      "(replaced by texture() function calls)\n", FlashBlipGame.printed(love)
    assert_equal SCRIPT.frames, love.frames.size
  end

  def test_the_translation_matches_love_frame_by_frame
    assert_frames_match_and_print_alike
  end

  def test_the_translation_mixes_what_love_mixes
    assert_mixes_match
  end

  # Both runs save the same progress, compressed and encoded as the game
  # writes it (player_progress.lua), byte for byte.
  def test_the_translation_saves_what_love_saves
    assert_predicate lota.output.status, :success?, lota.output.text
    assert_equal saved(love, TestHome::LOVE_FOLDER, PROGRESS), saved(lota, TestHome::LOTA_FOLDER, PROGRESS)
  end

  # Each of the game's threads runs in a Lota::Thread::Thread, as each of
  # LÖVE's runs in a love.thread Thread: the music's and the update
  # check's, which the probe counts.
  def test_the_translation_runs_its_threads_in_lota_threads
    assert_predicate lota.output.status, :success?, lota.output.text
    assert_equal 2, lota.report["threads"]
  end
end
