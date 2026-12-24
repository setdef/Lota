# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "parity_helper"

# What FLASH-BLIP's parity tests share: the game
# (github.com/plinkr/flash-blip, MIT, with the moonshine shaders it carries
# under MIT and 0BSD, and no other assets: it draws its text a rectangle a
# pixel, and makes its sounds and music from formulas), unchanged, in the
# reference love, and its Ruby translation in Lota (test/games/flash_blip),
# both under the script the including test class names SCRIPT, frame by
# frame. The game is the heaviest of the fixture games: every frame goes
# through four shaders (glow, a blur, scanlines, and a CRT's curve).
#
# The game is made for LÖVE 11.5 (its conf.lua sets t.version from
# product.env), so LÖVE 12 warns in a dialog before the window opens, which
# the harness answers, and it uses only names LÖVE 12 keeps, three of them
# deprecated, so it runs without a patch.
#
# The game generates its music in a love.thread thread and waits on the
# splash screen for it (music.lua:281-358, main.lua:563-569), and asks a
# server for a newer version in another (update_checker.lua:113-130), which
# the harness refuses in both engines alike, so no run reaches the network
# (Parity::OFFLINE, test/parity/offline_test.rb). The harness runs each
# thread to its end as it starts (wait_for_threads in
# test/parity/lua/conf.lua), and so does Lota's probe for each of the
# translation's Lota::Thread::Threads (test/parity/probe.rb), so the splash
# ends in frame 1 in both. Its first star color comes from a pairs loop
# (parallax.lua:13-16), whose order LuaJIT changes from run to run, which
# the harness fixes (sorted_pairs).
module FlashBlipGame
  GAME = File.join(Parity::ROOT, "test/fixtures/flash_blip/game")
  TRANSLATED = File.join(Parity::ROOT, "test/games/flash_blip")

  # What +run+ printed, each deprecation notice without the engine's name
  # or where the name was used, and with the settings function's name as
  # Lota's: LÖVE's notices begin "LOVE - Warning:" and Lota's "Lota -
  # Warning:" (Lota::Deprecation), each says where in its own files the
  # name was used, and Lota's error messages name Lota.conf where LÖVE's
  # name love.conf (translation rule 23).
  def self.printed(run)
    run.output.text.gsub(/^(?:LOVE|Lota) - Warning: (?:.*?:\d+: )?/, "Warning: ").gsub("in love.conf", "in Lota.conf")
  end

  # What a test class that includes this gets: LÖVE and Lota each run the
  # game once for every test of the class.
  module Runs
    def love
      @love ||= Parity::LoveRun.new(GAME, self::SCRIPT, Parity.directory)
    end

    # Lota runs the translation after LÖVE, listing the screens it showed
    # when the class names WATCH.
    def lota
      @lota ||= Parity::LotaRun.new(TRANSLATED, self::SCRIPT, love, File.dirname(love.frames_dir),
        watch: (self::WATCH if const_defined?(:WATCH)))
    end
  end

  def self.included(test)
    super
    test.extend(Runs)
  end

  def love
    self.class.love
  end

  def lota
    self.class.lota
  end

  # The file +name+ that +run+ saved under the game's identity
  # (product.env's PRODUCT_ID) in LÖVE's folder, or Lota in Lota's.
  def saved(run, folder, name)
    File.binread(File.join(TestHome.application_data(run.home), folder, "com.plinkr.flash_blip", name))
  end

  def assert_frames_match_and_print_alike
    assert_predicate lota.output.status, :success?, lota.output.text
    assert_nil lota.mismatch, lota.mismatch_message
    assert_equal self.class::SCRIPT.frames, lota.compared
    assert_equal FlashBlipGame.printed(love), FlashBlipGame.printed(lota)
  end

  # Both runs mix the same music and sounds, sample for sample: the music,
  # from the SoundData its thread generates, from frame 1.
  def assert_mixes_match
    assert_predicate lota.output.status, :success?, lota.output.text
    script = self.class::SCRIPT
    expected = File.binread(love.audio).unpack("e*")
    actual = File.binread(lota.audio).unpack("e*")
    differing = expected.each_index.find { |index| expected[index] != actual[index] }
    frame = differing && ((differing / 2 / (Parity::LOOPBACK_RATE / script.fps)) + 1)

    assert_nil differing, "first differing sample: #{differing}, in frame #{frame}"
    assert_equal script.frames * Parity::LOOPBACK_RATE / script.fps * 2, expected.size
    assert_equal expected.size, actual.size
  end
end
