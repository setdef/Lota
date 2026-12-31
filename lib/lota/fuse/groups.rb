# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Fuse
    # The groups of a game's Gemfile that its app gets, as Bundler's +with+
    # and +without+ settings for the game choose them. Fledge ships the
    # default group, and any other that +with+ lists (Fledge::Bundle::Groups,
    # at FLEDGE_REF).
    class Groups < ::Data.define(:with, :without)
      # The groups of the game in +folder+, by the settings Bundler reads
      # there: the game's own <tt>.bundle/config</tt>, or the folder
      # BUNDLE_APP_CONFIG names (Bundler.app_config_path), then the
      # environment, then the person's own settings.
      #
      # A group in +with+ leaves +without+, since Bundler sets up a group
      # both name (Bundler::Definition#requested_groups) and refuses a file
      # that names one in both (Bundler::Settings::Validator).
      def self.of(folder)
        require "bundler"
        settings = ::Bundler::Settings.new(Pathname.new(File.expand_path(ENV.fetch("BUNDLE_APP_CONFIG", ".bundle"), folder)))
        new(with: settings[:with], without: settings[:without] - settings[:with])
      end

      # Whether the app gets a gem that the Gemfile lists in +groups+.
      def ship?(groups)
        groups.intersect?([:default, *with] - without)
      end

      # Bundler's settings for a project whose app gets these groups, as its
      # <tt>.bundle/config</tt> has them, the level Bundler reads before any
      # other (Bundler::Settings#[] and #configs, at Bundler 4.1.4).
      def config
        %(---\nBUNDLE_WITHOUT: "#{without.join(':')}"\nBUNDLE_WITH: "#{with.join(':')}"\n)
      end
    end
  end
end
