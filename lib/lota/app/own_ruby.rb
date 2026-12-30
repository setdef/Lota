# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig"

module Lota
  module App
    # The Ruby inside Lota's app.
    #
    # It has the gems it came with, Lota among them, in a folder of the app.
    # The gems of games are never installed there: a developer installs them
    # with a copy of this Ruby (ShellRuby).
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

      # The environment of the developer's shell, given the one +env+ that
      # the app has. Fledge's launcher put this Ruby's commands first on the
      # PATH, where a +ruby+ would be this one and not the shell's. Windows
      # often spells the variable +Path+. A folder's name is bytes, which
      # needn't be valid in the locale's encoding.
      def shell_environment(env)
        env = env.transform_keys { |name| (name == "Path") ? "PATH" : name }
        path = env.fetch("PATH", "")
        first, *rest = path.b.split(File::PATH_SEPARATOR)
        return env unless first == RbConfig::CONFIG.fetch("bindir").b

        env.merge("PATH" => rest.join(File::PATH_SEPARATOR).force_encoding(path.encoding))
      end

      # The environment +env+ for a program on this Ruby: without the
      # variables of another, with this one's commands first on the PATH,
      # and with the gems in the folders +gems+ as well as its own. RubyGems
      # installs a gem in the first of +gems+, if there is one.
      #
      # RubyGems takes a gem from the first folder that has it. This Ruby's
      # comes first, since a developer's folder can have Lota's app, a gem
      # with the name, version, and platform of the library here.
      def environment(env, gems = [])
        env.reject { |name, _| name.match?(ANOTHER_RUBYS) }.merge(
          "GEM_HOME" => gems.fetch(0, folder),
          "GEM_PATH" => [folder, *gems].join(File::PATH_SEPARATOR),
          "PATH" => [RbConfig::CONFIG.fetch("bindir"), env["PATH"]].compact.join(File::PATH_SEPARATOR)
        )
      end
    end
  end
end
