# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "no_game_app"

# Builds Lota's app, which plays a game in one file, a .lota, or a game's
# folder, opened with it or dropped on its no-game screen, as LÖVE's own
# app plays a .love (doc/contributors/design/packaging.md, "A game in one
# file"). It is built as lota fuse builds a game, with Lota::Fuse and the
# Fledge it pins, from a folder of its own that holds no game: its entry
# script starts the game whose path its program is given, as a file
# manager gives the path of a file opened with it on Windows and Linux, or
# the file macOS opened it with, which arrives as an Apple event, and with
# none it starts the no-game screen, as the +lota+ program does
# (Lota::Boot). Like LÖVE's app, it plays a game unfused, so the game
# saves where the +lota+ program saves it, and restarts as it restarts;
# and as LÖVE's app carries LÖVE's version
# (platform/xcode/love.xcodeproj, MARKETING_VERSION), Lota's carries the
# version of the Lota it ships.
#
# LÖVE's app is named for the engine and known by the identifier
# org.love2d.love, so Lota's is named Lota and known by org.setdef.lota,
# the prefix Lota's phone host shares (ext/lota/phone/host). Its
# fledge.kdl adds what lota fuse never writes: what the app opens, as
# LÖVE's app opens a .love on every system and a folder on macOS
# (vendor/love/platform/xcode/macosx/love-macosx.plist,
# CFBundleDocumentTypes, and platform/unix/love.desktop.in, whose MimeType
# names only the game's), which Fledge offers the app for without making
# it their default (Fledge's docs/reference/fledge-kdl.md,
# "file-association", at Lota::Fuse::FLEDGE_REF).
class PlayerApp < NoGameApp
  # The app's name.
  NAME = "Lota"

  # The app's identity.
  IDENTITY = "Lota"

  # The reverse-DNS name the systems know the app by.
  IDENTIFIER = "org.setdef.lota"

  # A game in one file, as fledge.kdl associates the app with it: by its
  # extension, and by the MIME type a Linux desktop knows it by, of the
  # form of LÖVE's application/x-love-game.
  GAME_FILE = Node.build("file-association", "Lota game",
    children: [Node.build("extensions", "lota"), Node.build("mime-types", "application/x-lota-game")])

  # A game's folder, which LÖVE's app opens on macOS alone.
  GAME_FOLDER_TYPE = Node.build("file-association", "Folder", properties: { "folders" => true })

  # The app's program, on a desktop and on Android
  # (tasks/android_player_app.rb).
  ENTRY_SCRIPT = <<~RUBY
    # frozen_string_literal: true

    # Written by PlayerApp (tasks/player_app.rb), which writes it again on
    # every build. Plays the game the arguments this program is given
    # name, a .lota or a folder, as the lota program does, or shows the
    # no-game screen, which starts a game dropped on it, when they name
    # none. The game is not fused, as LÖVE's app plays a .love unfused,
    # and it restarts as the lota program restarts it (Lota::Restart).
    #
    # On macOS a file opened with the app arrives as an Apple event, not
    # as an argument, so unless the program runs in a terminal it asks
    # for one first and puts it ahead of the arguments, as LÖVE's main
    # does (src/love.cpp:105-120); the game it names then starts again
    # with it when it restarts, as LÖVE keeps it.
    RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
    require "lota"

    module Lota
      argv = ARGV.dup
      unless $stdin.tty?
        dropped = Native.check_drop_events
        argv.unshift(dropped) unless dropped.empty?
      end
      exit Boot.new(nil, argv).call
    end
  RUBY

  # Prepares to build the app into the folder +out+, as NoGameApp does.
  def initialize(gem_file, out, platform: PlayerApp.this_platform)
    super(gem_file, out, name: NAME, identity: IDENTITY, identifier: IDENTIFIER, platform:)
  end

  # What the app opens: a game in one file, and on macOS a folder.
  def file_associations
    [GAME_FILE, *(@platform.include?("darwin") ? [GAME_FOLDER_TYPE] : [])]
  end

  # lota fuse's nodes, with what the app opens.
  private def fledge_nodes(name, identity, folder)
    [*super, *file_associations]
  end

  # The entry script: the game at the path the program is given, with the
  # arguments after it, or the no-game screen when it is given none.
  private def entry_script(_folder)
    ENTRY_SCRIPT
  end
end
