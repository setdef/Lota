# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require_relative "../fuse/lockfile"
require_relative "../version"
require_relative "exec"

module Lota
  module App
    # The gems that a game runs with on Lota's Ruby, as its +Gemfile+ and
    # +Gemfile.lock+ list them.
    #
    # The app's Bundler has set up the app's own gems by the time a game
    # starts. Bundle has it set up the game's in the same process, as
    # <tt>bundle exec</tt> does. Lota is among them, whether the +Gemfile+
    # asks for it or not: the gem inside the app has the name, version, and
    # platform of the one a +Gemfile.lock+ locks.
    class Bundle
      # The error Bundle raises when a game's gems can't be set up, with a
      # message for the game's developer.
      class Error < StandardError; end

      # Prepares the bundle of the +Gemfile+ at +gemfile+, for a process
      # that is to have +environment+, one of OwnRuby#environment's.
      def initialize(gemfile, environment)
        @gemfile = gemfile
        @environment = environment
      end

      # Sets the bundle up in this process, and gives it the environment.
      # Raises Error, saying which gem is missing and what to run, or
      # that the game locks another version of Lota. It prints nothing, so
      # all that a run prints is the game's.
      def set_up
        check_lota
        ENV.replace(@environment.except("BUNDLE_LOCKFILE").merge("BUNDLE_GEMFILE" => @gemfile))
        Gem.clear_paths
        ::Bundler.reset!
        ::Bundler.ui.silence { ::Bundler.setup }
      rescue ::Bundler::BundlerError => e
        raise Error, "Bundler can't set up the gems of #{@gemfile} on Lota's Ruby, #{RUBY_VERSION}:\n#{e.message}\n#{advice(e)}"
      end

      # Bundler would say only that the locked Lota isn't installed, and
      # installing it on this Ruby would put one app inside another.
      private def check_lota
        lockfile = "#{@gemfile}.lock"
        return unless File.file?(lockfile)

        locked = Fuse::Lockfile.read(lockfile).versions("lota") - [VERSION]
        return if locked.empty?

        raise Error, "#{lockfile} locks Lota #{locked.join(', ')}, and this is Lota #{VERSION}. To run the game on the one it " \
          "locks, run bundle exec lota . in #{folder}. To move the game to this one, run #{Exec::NAME} bundle update lota there."
      end

      private def advice(error)
        return "" unless error.is_a?(::Bundler::GemNotFound) || error.is_a?(::Bundler::GitError)

        "To install the game's gems for Lota's Ruby, run #{Exec::NAME} bundle install in #{folder}."
      end

      private def folder
        File.dirname(@gemfile)
      end
    end
  end
end
