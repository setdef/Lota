# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "lota"
require "stringio"
require_relative "left_state"

module Lota
  # Brings the engine up for tests that draw, as the lota program brings it up for
  # a game: with Lota::Boot, from the conf.rb that translates Lövetest's own
  # (test/lovetest/conf.rb).
  module ::EngineHelper
    # The folder whose conf.rb configures the tests' window. It holds no
    # main.rb, so booting it runs no game.
    CONF = File.expand_path("lovetest", __dir__)

    # Opens the modules and the window Lövetest's conf.lua asks for, once
    # per process, unless the lota program already opened them, as it does for
    # test/lovetest/game. Call it from the main thread.
    def self.open_window
      @open_window ||= booted? || boot
    end

    # Opens the engine's modules +names+, such as +:Image+, alone, with no
    # window, for a check that needs no more of the engine.
    def self.open_modules(*names)
      names.each { |name| Native.const_get(name).open }
    end

    # Turns the drawing of deprecation notices off for a test that compares
    # a frame, and answers whether it was on. The engine draws a notice over
    # every frame for 20 seconds after the latest name is marked
    # (graphics/Deprecations.cpp:41-130), and the tests that share a process
    # mark deprecated names of their own, which a frame the test compares
    # would show. Pass the answer to +show_deprecation_notices+ after the
    # test.
    def self.hide_deprecation_notices
      was = Lota.deprecation_output?
      Lota.deprecation_output = false
      was
    end

    # Turns the drawing of deprecation notices back on if +was+ says it was
    # on. Turning output on prints the notice of each name used once, which
    # a test has no use for.
    def self.show_deprecation_notices(was)
      return unless was

      stdout = $stdout
      $stdout = StringIO.new
      begin
        Lota.deprecation_output = true
      ensure
        $stdout = stdout
      end
    end

    # Forgets every deprecated name used, so that a test can expect a name's
    # notice: a process prints it once, on the name's first use, and the tests
    # that share a process run in any order. Call it before the use whose
    # notice the test expects, and before turning output on, which prints the
    # notice of each name used once.
    def self.forget_deprecations
      Deprecation.instance_variable_get(:@deprecated).clear
    end

    private_class_method def self.booted?
      Native::Graphics.open? && Lota::Graphics.active?
    end

    # Booting opens the window, which SDL_MAC_BACKGROUND_APP keeps from
    # activating the program (test/test_helper.rb), but a click of the
    # person at the computer still could, and give the window keyboard
    # focus, which SDL lets go of every held key on losing
    # (SDL_SetKeyboardFocus, SDL 3.4.10, src/events/SDL_keyboard.c), as when
    # the person clicks elsewhere, so a test holding a key could find it let
    # go. With the test extension loaded, the program stays in the
    # background for good (LotaNativeTest.stay_in_background), and its
    # windows never take focus but where a test asks for it.
    private_class_method def self.boot
      BootSequence.new(CONF).init
      LotaNativeTest.stay_in_background if defined?(LotaNativeTest)
      LeftState.share
      true
    end
  end
end
