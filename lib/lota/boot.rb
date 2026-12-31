# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "boot_sequence"

module Lota
  # Starts a game from its folder, as LÖVE's boot.lua starts one.
  #
  # A game is a folder holding conf.rb and main.rb. An app of its own, such
  # as a phone's, starts from an entry script, which has to read the game's
  # settings, open the modules it wants, open its window, and run its loop,
  # in the order LÖVE does them.
  #
  # A Boot does all of that. <tt>lota fuse</tt> writes the entry script of a
  # desktop's app, and the +lota+ program needs none.
  #
  # Use it in the entry script of an app that you package yourself.
  #
  # An error in the game shows LÖVE's error screen in the game's window,
  # with Ruby's backtrace, or whatever the game's own
  # <tt>Lota.errorhandler</tt> shows.
  #
  # === Example
  #
  #   require "lota"
  #
  #   exit Lota::Boot.new(File.join(__dir__, "game", "pong"), ARGV, fused: true).call
  class Boot
    # Prepares to start the game in the folder +path+, or the game the
    # program's +arguments+ name.
    #
    # [path] String path of the game's folder, or +nil+ to take the game
    #   from +arguments+, as the +lota+ program does.
    # [arguments] Array of String arguments, read as love.boot reads the
    #   program's: LÖVE's options, such as <tt>--fused</tt>
    #   and <tt>--renderers opengl</tt>, wherever they are, then, when
    #   +path+ is +nil+, the game's path, a folder, a <tt>.lota</tt>, or
    #   a Ruby file to run in the game's place of main.rb
    #   (boot.lua:98-128). What is left the game's load callback
    #   receives.
    # [fused] Whether the game is fused into an application of its own, as
    #   a shipped game is, which LÖVE's boot.lua decides from where it
    #   found the game (boot.lua:76-96) and Lota from who starts it:
    #   the +lota+ program leaves it +false+, unless the arguments hold
    #   <tt>--fused</tt>, and the entry script
    #   <tt>lota fuse</tt> writes, which ships a game, passes +true+. A
    #   fused game saves in the system's application data folder under its
    #   identity alone, where LÖVE's fused games save; one that is not
    #   saves in a +Lota+ folder there (doc/contributors/design/game.md).
    #   Only the first Boot in a process sets it, as LÖVE sets it once
    #   (Lota::Filesystem.fused=).
    #
    # Given <tt>--lota-check</tt> first among +arguments+, a game that is
    # +fused+ checks itself in place of running (call).
    #
    # === Examples
    #
    #   Lota::Boot.new("games/pong", ["--two-players"])
    #   Lota::Boot.new("Pong.app/Contents/Resources/game", fused: true)
    #   Lota::Boot.new(nil, ["games/pong", "--two-players"])
    def initialize(path, arguments = [], fused: false)
      @sequence = BootSequence.new(path, arguments, fused:)
    end

    # Runs the game until it quits, and returns the program's exit status,
    # as boot.lua's root function (lines 470-521) runs love.boot,
    # love.init, and love.run's frame, with LÖVE's error handling.
    #
    # On iOS it doesn't return: however a run ends, by a quit, the error
    # screen, or a failure to boot, the game starts again, as a LÖVE game
    # does there, after a line that gives the run's status, such as "Lota:
    # the game quit with status 0, so it starts again, as a LÖVE game does
    # on iOS." So code after call doesn't run there. Kernel#exit still ends
    # the program.
    #
    # An error in booting the engine prints its error and returns 1. An
    # error your game raises from conf.rb onward goes to
    # <tt>Lota.errorhandler</tt>, whose frame then runs in place of the
    # game's until it returns a status, or the program exits with 1 when
    # the handler returns +nil+. An error in the error handler itself is
    # printed, and the program exits with 1.
    #
    # Lota drains its release queue after every frame, so that graphics
    # objects Ruby's garbage collector freed on another thread are released
    # on the main thread (doc/contributors/design/engine.md). A frame that
    # returns an Integer or Float exits with it; any other truthy value exits
    # with 0, as LÖVE's love.cpp treats a value that is not a number. A frame
    # that returns <tt>"restart"</tt>, alone or first in an Array with the
    # value the game restarts with, as love.run returns them after
    # Lota::Event.restart (callbacks.lua:177-187), ends the game as a quit
    # ends it, and call runs it again in this process with that value, as
    # love.cpp's main runs it again. Raises TypeError,
    # before anything ends, for a restart value that cannot cross.
    #
    # Once Lota.run has returned its frame, each new frame, the error
    # handler's too, goes to the event module before it first runs, as
    # boot.lua hands it to love.event._setDefaultModalDrawCallback (lines
    # 510-514). While the system holds the window in a loop of its own, as
    # Windows does while the player drags its title bar or edge, the event
    # module runs that frame from inside the pump, so the game keeps
    # drawing (Lota::Event.modal_draw_callback=, which a game's own
    # callable overrides). The frame is called there with no error
    # handling of boot's: what it raises comes out of that pump, and so
    # reaches the error handler from the frame the pump is in. When call
    # returns the event module lets go of the frame, as LÖVE's goes with
    # its Lua state.
    #
    # An app whose program is given <tt>--lota-check</tt> first runs no game
    # and doesn't open a window. It loads the game's conf.rb and main.rb, and
    # then each gem that the app ships, and returns 0, or 1 when something is
    # missing or raises, having said what.
    #
    # === Example
    #
    #   status = Lota::Boot.new("games/pong").call
    def call
      @sequence.call
    end
  end
end
