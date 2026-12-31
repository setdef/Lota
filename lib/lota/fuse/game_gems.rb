# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "digest"
require "fileutils"
require_relative "../version"
require_relative "groups"
require_relative "lockfile"

module Lota
  class Fuse
    # The gems of a game that has a Gemfile, as the project its app is built
    # from takes them.
    #
    # The project evaluates the game's Gemfile, and starts from the game's
    # lockfile and from what its <tt>vendor/cache</tt> holds, so Bundler
    # keeps the versions the game was made with. It is locked for one
    # platform, the app's.
    #
    # The Lota that the app ships is always the one that builds it. The gem
    # of Lota's that developers install has the same name, version, and
    # platform, and holds a whole Ruby
    # (doc/contributors/design/packaging.md, "One name, two gems"). So a gem
    # of Lota's in the game's <tt>vendor/cache</tt> stays behind, and so
    # does a checksum of one in its lockfile.
    #
    # === Example
    #
    #   gems = Lota::Fuse::GameGems.new("games/sample_game", "arm64-darwin")
    #   gems.gemfile("game/SampleGame") # => "eval_gemfile \"game/SampleGame/Gemfile\"\n"
    #   gems.write("dist/project")
    #   gems.lock_commands # => [["lock", "--add-platform", "arm64-darwin", "--add-checksums"]]
    #   Lota::Fuse::GameGems.pin("dist/project", "lota-0.9.1-arm64-darwin.gem")
    class GameGems
      # The file name of any gem of Lota's.
      LOTA_GEM = /\Alota-\d.*\.gem\z/

      # Gives the lockfile of the project in +project+ the SHA-256 of
      # +gem+, the path of the Lota gem it ships, so that Fledge takes the
      # file in the project's <tt>vendor/cache</tt>, and never one of the
      # same name that a gem server has.
      def self.pin(project, gem)
        lockfile = File.join(project, "Gemfile.lock")
        build = File.basename(gem, ".gem").delete_prefix("lota-")
        File.write(lockfile, Lockfile.with_checksum(File.read(lockfile), "lota", build, Digest::SHA256.file(gem).hexdigest))
      end

      # The Lockfile of the game.
      attr_reader :locked

      # The gems of the game in +folder+, for an app for +platform+, one of
      # PLATFORMS.
      def initialize(folder, platform)
        @folder = folder
        @platform = platform
        @locked = Lockfile.read(File.join(folder, "Gemfile.lock"))
      end

      # The project's Gemfile, but for its comments: the game's, evaluated at
      # the path +at+ in the project, where the game's copy is, so that its
      # paths are read from there, and Lota, unless the game's asks for it.
      def gemfile(at)
        game = "eval_gemfile #{"#{at}/Gemfile".inspect}\n"
        locked.depends_on?("lota") ? game : %(#{game}\ngem "lota", "#{VERSION}"\n)
      end

      # Writes the project's lockfile and its <tt>vendor/cache</tt> into the
      # folder +project+.
      def write(project)
        copy_cache(File.join(project, "vendor", "cache"))
        lockfile = File.read(File.join(@folder, "Gemfile.lock"))
        File.write(File.join(project, "Gemfile.lock"), Lockfile.without_checksums(lockfile, "lota"))
      end

      # The Bundler commands that lock the project, each as what follows
      # <tt>bundle</tt>. The lockfile first loses its other platforms, whose
      # builds the project does not hold, in a command of its own, since
      # Bundler resolves for every platform a lockfile names before it
      # removes any when it is also asked for checksums
      # (Bundler::CLI::Lock#run); then it gains the app's, in the form
      # Lota's gem names it, which Fledge's runtime takes.
      def lock_commands
        others = locked.other_platforms(@platform)
        [*(others.empty? ? [] : [["lock", "--remove-platform", *others]]), ["lock", "--add-platform", @platform, "--add-checksums"]]
      end

      # Copies the game's <tt>vendor/cache</tt> to +cache+, but for the
      # builds the lockfile locks for other platforms, which Bundler would
      # keep in the project's lockfile without a checksum, and which Fledge
      # refuses (its docs/how-to/gem-sources.md, "No network, or a gem no
      # server has"), and but for any gem of Lota's.
      private def copy_cache(cache)
        FileUtils.mkdir_p(cache)
        from = File.join(@folder, "vendor", "cache")
        return unless File.directory?(from)

        others = locked.other_builds(@platform)
        Dir.each_child(from) do |child|
          next if others.include?(child) || LOTA_GEM.match?(child)

          FileUtils.cp_r(File.join(from, child), cache, preserve: true)
        end
      end
    end
  end
end
