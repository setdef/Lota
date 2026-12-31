# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require_relative "app/bundle"
require_relative "app/own_ruby"
require_relative "app/shell_ruby"
require_relative "cli"

module Lota
  # Lota as the app that developers install.
  #
  # A developer installs Lota as the gem +lota+, an app that Fledge packed
  # with a Ruby of its own (doc/contributors/design/packaging.md, "Lota is
  # an app"). A game then runs on that Ruby, the one it runs on in the app
  # that its players get, whatever Ruby the developer has.
  #
  # App is what that app does around the program that Lota::CLI is. It keeps
  # the developer's Ruby out of the game, and gives a game that has a
  # Gemfile its gems, which the developer installed with a copy of the same
  # Ruby (ShellRuby).
  #
  # === Example
  #
  #   # The app's program:
  #   exit Lota::App.call(ARGV)
  module App
    # Runs the +lota+ program with the arguments +argv+, as Lota::CLI.call
    # does, and returns its exit status.
    #
    # First it takes the variables of the developer's Ruby out of the
    # environment (OwnRuby#environment). A game in a folder with a
    # +Gemfile+ gets the gems of its bundle. Every other game, a
    # <tt>.lota</tt> and a Ruby file among them, has Lota and Ruby's
    # standard library alone, as in an app.
    #
    # Prints what is wrong with the bundle and returns 1 when Bundler can't
    # set it up. It never installs a gem.
    #
    # [ruby] The OwnRuby the program runs on.
    # [gemfile] String path of the app's +Gemfile+, which has Lota alone.
    def self.call(argv, ruby: OwnRuby.new, gemfile: ::Bundler.default_gemfile.to_s)
      env = ruby.shell_environment(::Bundler.original_env)
      Bundle.new(gemfile, ruby.environment(env)).set_up
      CLI.call(argv) { |boot| game_bundle(boot.folder, ruby, env)&.set_up }
    rescue Bundle::Error => e
      warn "lota: #{e.message}"
      1
    end

    # The Bundle of the game in +folder+, for a developer whose shell has
    # the environment +env+, or +nil+ for a game with no +Gemfile+, or no
    # folder.
    def self.game_bundle(folder, ruby, env)
      gemfile = folder && File.join(folder, "Gemfile")
      return unless gemfile && File.file?(gemfile)

      shell_ruby = ShellRuby.in(folder.to_s, env)
      Bundle.new(gemfile, ruby.environment(env, shell_ruby.gems), advice: shell_ruby.advice)
    end
  end
  private_constant :App
end
