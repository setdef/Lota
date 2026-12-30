# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require_relative "own_ruby"

module Lota
  module App
    # The program that runs a command on Lota's Ruby
    # (sig/lota/app/exec.rbs).
    module Exec
      NAME = "lota-exec"

      # The folder that holds lota.rb, for a Ruby whose Gemfile doesn't ask
      # for Lota, as a game's needn't.
      LIBRARY = File.expand_path("../..", __dir__.to_s)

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

      # Bundler switches to the version that a lockfile's BUNDLED WITH has,
      # unless its version setting is "system". The one that came with a
      # developer's older Ruby may not run on this one: Bundler 2.6.9 fails
      # on Ruby 4.1 for a gem from a folder.
      def self.environment(env, commands, ruby)
        ours = ruby.environment(env, [ruby.gems, ruby.folder])
        path = [commands, File.join(ruby.gems, "bin"), ours.fetch("PATH")].join(File::PATH_SEPARATOR)
        { "BUNDLE_VERSION" => "system", **ours, "PATH" => path, "RUBYLIB" => LIBRARY }
      end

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
