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
    # The Ruby inside Lota's app (sig/lota/app/own_ruby.rbs).
    class OwnRuby
      # Bundler's own settings, such as a login for a gem server, aren't
      # among these.
      ANOTHER_RUBYS = /\A(?:RUBY|GEM_|BUNDLER_|GEMRC\z|BUNDLE_BIN_PATH\z)/i

      attr_reader :folder

      def initialize(folder: Gem.dir)
        @folder = folder
      end

      def gems(env = ENV.to_h)
        platform = Fuse.platform_name(Fuse.this_platform) || RUBY_PLATFORM
        File.join(CacheFolder.of("gems", env), "#{Gem.ruby_api_version}-#{platform}")
      end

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
