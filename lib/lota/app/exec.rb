# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require_relative "own_ruby"

module Lota
  module App
    # The program that runs a command on Lota's Ruby.
    #
    # A game's tests, +irb+, and Bundler have to run on the Ruby that the
    # game runs on, and a developer's shell finds the developer's. The gem
    # +lota+ installs this program beside +lota+, which takes only what
    # LÖVE's +love+ takes.
    #
    # === Example
    #
    #   # lota-exec bundle install
    #   exit Lota::App::Exec.call(["bundle", "install"], commands: "/path/to/the/app")
    module Exec
      # The program's name.
      NAME = "lota-exec"

      # The folder of Lota's Ruby files, where <tt>require "lota"</tt> finds
      # them in each Ruby that the command starts, though a game's Gemfile
      # needn't ask for Lota.
      LIBRARY = File.expand_path("../..", __dir__.to_s)

      # Becomes the command +words+, and so doesn't return. Prints the
      # usage and returns 0 given <tt>--help</tt> or <tt>-h</tt>, or 2 given
      # nothing. When the command can't run, prints why and returns 127 if
      # there is none, and otherwise 126, as +env+ does.
      #
      # [commands] String path of the folder of the app's own programs.
      # [ruby] The OwnRuby to run on.
      # [kernel] What replaces the process, with +exec+.
      def self.call(words, commands:, ruby: OwnRuby.new, kernel: Kernel)
        command, *arguments = words
        if command.nil? || %w[--help -h].include?(command)
          puts usage
          return command ? 0 : 2
        end

        ENV.replace(environment(::Bundler.original_env, commands, ruby))
        kernel.exec([command, command], *arguments)
      rescue SystemCallError => e
        warn "#{NAME}: can't run the command: #{e.message}"
        e.is_a?(Errno::ENOENT) ? 127 : 126
      end

      # The environment +env+ for a command: that of OwnRuby#environment,
      # with the app's programs, the commands of games' gems, and those of
      # Lota's Ruby first on the PATH.
      #
      # Bundler switches to the version that a lockfile's BUNDLED WITH has,
      # unless its version setting is "system". The one that came with a
      # developer's older Ruby may not run on this one: Bundler 2.6.9 fails
      # on Ruby 4.1 for a gem from a folder.
      def self.environment(env, commands, ruby)
        ours = ruby.environment(env, [ruby.gems, ruby.folder])
        path = [commands, File.join(ruby.gems, "bin"), ours.fetch("PATH")].join(File::PATH_SEPARATOR)
        { "BUNDLE_VERSION" => "system", **ours, "PATH" => path, "RUBYLIB" => LIBRARY }
      end

      # The text <tt>--help</tt> prints.
      def self.usage
        <<~USAGE
          Usage: #{NAME} COMMAND [ARGUMENTS...]

          Runs a command on Lota's Ruby, #{RUBY_VERSION}, the one that lota runs a
          game on, with the gems that games have there. In your game's folder:

              #{NAME} bundle install          installs the gems of the game's Gemfile
              #{NAME} bundle exec rake test   runs the game's tests
              #{NAME} irb                     starts irb
        USAGE
      end
    end
  end
end
