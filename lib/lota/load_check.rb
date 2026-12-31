# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # Checks that an app holds what its game needs to start, without a window.
  #
  # What an app lacks, such as a gem in a group that stayed out of it, shows
  # only once the app runs, and a CI runner can't open a game's window. So an
  # app whose program is given ARGUMENT first loads the game's conf.rb and
  # main.rb, and then each gem that the app ships, and ends there
  # (Lota::Boot#call).
  #
  # main.rb loads before the gems do, so that a <tt>require</tt> it lacks is
  # found, rather than answered by the check's own.
  module LoadCheck
    # The argument that has an app check itself. Boot reads it only as an
    # app's first, so every other argument stays the game's.
    ARGUMENT = "--lota-check"

    # The settings with which SDL shows nothing and OpenAL Soft plays
    # nothing, so that neither looks for a display or a sound card, which a
    # CI runner lacks.
    UNSEEN = { "SDL_VIDEO_DRIVER" => "dummy", "ALSOFT_DRIVERS" => "null" }.freeze

    # What a game reads that made something of Lota::Graphics as main.rb
    # loaded, which works in the app, whose window is open by then.
    WINDOWLESS = "The check doesn't open a window. To check this game, make its images, fonts, and the like in Lota.load, or later."

    # Loads the game's code, which the block does, and then the app's gems.
    # Prints what loaded and returns 0, or prints what stood in the way on
    # standard error and returns 1.
    #
    # [env] The environment that SDL and OpenAL Soft read.
    # [bundler] What requires the gems of the app's Gemfile (load_gems).
    def self.call(env: ENV, **)
      env.update(UNSEEN)
      yield
      puts "The game's code loads, and so do the app's gems: #{load_gems(**).join(', ')}."
      0
    rescue *Callbacks::ERRORS, SystemExit => e
      warn "The game's code or one of its gems doesn't load:\n#{e.full_message(highlight: false)}"
      warn WINDOWLESS if e.message.include?("cannot function without a window")
      1
    end

    # Requires each gem that the app's Gemfile lists and the app ships, as
    # Bundler.require does, and returns their names. An app without Bundler
    # fails the check here, after its game's code.
    private_class_method def self.load_gems(bundler: ::Bundler)
      bundler.require(*shipped_groups(bundler.definition)).map(&:name)
    end

    # The groups of the Gemfile that +definition+ read whose gems for this
    # platform are all in the app. A group that stayed out of it has one
    # that isn't.
    private_class_method def self.shipped_groups(definition)
      left_out = definition.dependencies.select(&:should_include?) - definition.requested_dependencies
      definition.groups - left_out.flat_map(&:groups)
    end
  end
  private_constant :LoadCheck
end
