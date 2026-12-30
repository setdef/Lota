# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "bundler"
require_relative "app/bundle"
require_relative "app/own_ruby"
require_relative "cli"

module Lota
  # Lota as the app that developers install (sig/lota/app.rbs).
  module App
    def self.call(argv, ruby: OwnRuby.new, gemfile: ::Bundler.default_gemfile.to_s)
      Bundle.new(gemfile, ruby.environment(::Bundler.original_env, [ruby.folder])).set_up
      CLI.call(argv) { |boot| game_bundle(boot.folder, ruby)&.set_up }
    rescue Bundle::Error => e
      warn "lota: #{e.message}"
      1
    end

    def self.game_bundle(folder, ruby)
      gemfile = folder && File.join(folder, "Gemfile")
      return unless gemfile && File.file?(gemfile)

      Bundle.new(gemfile, ruby.environment(::Bundler.original_env, [ruby.gems, ruby.folder]))
    end
  end
end
