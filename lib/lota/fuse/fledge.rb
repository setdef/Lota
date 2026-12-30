# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"

module Lota
  class Fuse
    # The Fledge that Fuse builds with, a gem in a bundle of its own
    # (sig/lota/fuse/fledge.rbs).
    class Fledge
      SERVER = "https://rubygems.org"

      LOCKFILE = File.join(__dir__.to_s, "fledge.lock")

      def self.cache(env = ENV.to_h)
        base = env["XDG_CACHE_HOME"].to_s
        base = File.join(Dir.home, ".cache") if base.empty?
        File.join(base, "lota", "fledge")
      end

      def initialize(folder, ref:, cache: Fledge.cache)
        @folder = folder
        @ref = ref
        @cache = cache
      end

      def version
        @ref.delete_prefix("v")
      end

      def write
        FileUtils.rm_rf(@folder)
        FileUtils.mkdir_p(@folder)
        File.write(File.join(@folder, "Gemfile"), gemfile)
        FileUtils.cp(LOCKFILE, File.join(@folder, "Gemfile.lock")) if pinned?
      end

      # Bundler would otherwise install the gem among this Ruby's own, and
      # put its fledge command ahead of one the developer installed.
      def settings
        { "BUNDLE_PATH" => @cache }
      end

      def announcement
        "Fledge #{version} builds the app. Unless it is in #{@cache} already, Bundler downloads it there from #{SERVER}, " \
          "about 30 MB."
      end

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
