# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig"
require_relative "../cache_folder"
require_relative "../fuse"

module Lota
  module App
    # The Ruby inside Lota's app.
    #
    # It has the gems it came with, Lota among them, in a folder of the app.
    # The gems of games go in a folder of the developer's cache, so that a
    # newer Lota finds them, and installing one changes nothing in the app.
    class OwnRuby
      # The names of the variables that change what a Ruby loads, and those
      # that <tt>bundle exec</tt> gives a program.
      #
      # Bundler's own settings, such as a login for a gem server, aren't
      # among these.
      ANOTHER_RUBYS = /\A(?:RUBY|GEM_|BUNDLER_|GEMRC\z|BUNDLE_BIN_PATH\z)/i

      # The folder of the gems it came with.
      attr_reader :folder

      # Prepares the Ruby whose gems are in +folder+: by default the one
      # that runs this.
      def initialize(folder: Gem.dir)
        @folder = folder
      end

      # The folder for the gems of games, for this Ruby's ABI and platform:
      # in <tt>lota/gems</tt> in the XDG_CACHE_HOME of +env+, or in
      # <tt>.cache</tt> in the home folder.
      #
      # === Example
      #
      #   Lota::App::OwnRuby.new.gems # => "/home/you/.cache/lota/gems/4.1.0-x86_64-linux-gnu"
      def gems(env = ENV.to_h)
        platform = Fuse.platform_name(Fuse.this_platform) || RUBY_PLATFORM
        File.join(CacheFolder.of("gems", env), "#{Gem.ruby_api_version}-#{platform}")
      end

      # The environment +env+ for a program on this Ruby: without the
      # variables of another, with this one's commands first on the PATH,
      # and with the gems in +folders+, the first of which is where RubyGems
      # installs one.
      def environment(env, folders)
        env.reject { |name, _| name.match?(ANOTHER_RUBYS) }.merge(
          "GEM_HOME" => folders.fetch(0),
          "GEM_PATH" => folders.join(File::PATH_SEPARATOR),
          "PATH" => [RbConfig::CONFIG.fetch("bindir"), env["PATH"]].compact.join(File::PATH_SEPARATOR)
        )
      end
    end
  end
end
