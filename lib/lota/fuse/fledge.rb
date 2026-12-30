# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "../cache_folder"

module Lota
  class Fuse
    # The Fledge that Fuse builds with, a gem in a bundle of its own.
    #
    # Fledge's gem holds the whole of Fledge's app, its Ruby included, so
    # Bundler installs that one gem and compiles nothing. The bundle has a
    # folder of its own, with a Gemfile for the one release and, for the
    # release Lota pins, a lockfile with the SHA-256 of its gem for each
    # platform. Bundler refuses a file with another. The gem is kept in a
    # cache, so later builds need no network for it, and this Ruby's own
    # gems and commands stay as they are.
    #
    # === Example
    #
    #   fledge = Lota::Fuse::Fledge.new("dist/fuse-tools", ref: Lota::Fuse.fledge_ref)
    #   fledge.write
    #   system(fledge.settings, "bundle", "install", chdir: "dist/fuse-tools")
    class Fledge
      # The gem server Fledge comes from.
      SERVER = "https://rubygems.org"

      # The path of the lockfile for FLEDGE_REF.
      LOCKFILE = File.join(__dir__.to_s, "fledge.lock")

      # The folder that keeps the gem: <tt>lota/fledge</tt> in the
      # XDG_CACHE_HOME of +env+, or in <tt>.cache</tt> in the home folder,
      # beside Fledge's own cache.
      def self.cache(env = ENV.to_h)
        CacheFolder.of("fledge", env)
      end

      # Prepares the bundle in +folder+ for the release of Fledge whose tag
      # is +ref+, whose gem +cache+ keeps.
      def initialize(folder, ref:, cache: Fledge.cache)
        @folder = folder
        @ref = ref
        @cache = cache
      end

      # The release's number.
      def version
        @ref.delete_prefix("v")
      end

      # Writes the bundle's Gemfile, and its lockfile for the release that
      # Lota pins, in place of what the folder holds.
      def write
        FileUtils.rm_rf(@folder)
        FileUtils.mkdir_p(@folder)
        File.write(File.join(@folder, "Gemfile"), gemfile)
        FileUtils.cp(LOCKFILE, File.join(@folder, "Gemfile.lock")) if pinned?
      end

      # The Bundler settings the bundle needs, as environment variables.
      #
      # Bundler would otherwise install the gem among this Ruby's own, and
      # put its fledge command ahead of one the developer installed.
      def settings
        { "BUNDLE_PATH" => @cache }
      end

      # What Fuse says before Bundler installs the bundle.
      def announcement
        "Fledge #{version} builds the app. Unless it is in #{@cache} already, Bundler downloads it there from #{SERVER}, " \
          "about 30 MB."
      end

      # What to do when Bundler can't install the bundle.
      def advice
        "Bundler says above why. When it couldn't reach #{SERVER}, check this computer's network, then fuse again. When it " \
          "found mismatched checksums, the file isn't the one Fledge published, so don't turn the check off."
      end

      private def pinned?
        @ref == FLEDGE_REF
      end

      private def gemfile
        <<~RUBY
          # frozen_string_literal: true

          # Written by lota fuse, which writes it again on every build. Fledge
          # runs from this bundle, apart from the project's, so that Bundler
          # installs none of the game's gems and Fledge is none of the app's.
          source "#{SERVER}"

          gem "fledge", "#{version}"
        RUBY
      end
    end
  end
end
