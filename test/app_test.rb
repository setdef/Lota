# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/app"

# What Lota's app does around the lota program, short of running a game:
# the environment it gives one, where games' gems go, and the command that
# lota-exec becomes. test/app_bundle_test.rb runs games.
class AppTest < Minitest::Test
  RUBY = Lota::App::OwnRuby.new(folder: "/app/gems")

  # Notes the command it is asked to become, or raises +error+.
  class Becoming
    attr_reader :command, :env

    def initialize(error = nil)
      @error = error
    end

    def exec(command, *arguments)
      raise @error if @error

      @env = ENV.to_h
      @command = [command, *arguments]
      0
    end
  end

  def setup
    super
    @env = ENV.to_h
  end

  def teardown
    ENV.replace(@env)
    super
  end

  def test_another_rubys_variables_are_left_out_and_bundlers_settings_stay
    others = %w[RUBYOPT RUBYLIB GEM_HOME GEMRC BUNDLER_VERSION BUNDLE_BIN_PATH].to_h { |name| [name, "another"] }
    kept = { "BUNDLE_GEMS__EXAMPLE__COM" => "a:b", "HOME" => "/home/you" }
    separator = File::PATH_SEPARATOR

    assert_equal(
      kept.merge(
        "GEM_HOME" => "/games",
        "GEM_PATH" => "/games#{separator}/app/gems",
        "PATH" => "#{RbConfig::CONFIG.fetch('bindir')}#{separator}/bin"
      ),
      RUBY.environment({ **others, **kept, "PATH" => "/bin" }, ["/games", "/app/gems"])
    )
  end

  def test_games_gems_go_in_the_cache_apart_for_each_ruby_and_platform
    platform = Lota::Fuse.platform_name(Lota::Fuse.this_platform) || RUBY_PLATFORM

    assert_equal "/cache/lota/gems/#{Gem.ruby_api_version}-#{platform}", RUBY.gems({ "XDG_CACHE_HOME" => "/cache" })
    assert_equal File.join(Dir.home, ".cache", "lota", "fledge"), Lota::CacheFolder.of("fledge", { "XDG_CACHE_HOME" => "" })
  end

  # Runs lota-exec with +words+, and returns what it printed, what it
  # returned, and the kernel it was given.
  def lota_exec(*words, error: nil)
    kernel = Becoming.new(error)
    status = nil
    out, err = capture_io { status = Lota::App::Exec.call(words, commands: "/app", ruby: RUBY, kernel:) }
    [out, err, status, kernel]
  end

  def test_lota_exec_becomes_the_command_with_the_apps_commands_first_on_the_path
    ENV["RUBYOPT"] = "#{ENV.fetch('RUBYOPT', '')} -W1".strip
    _, _, _, kernel = lota_exec("bundle", "exec", "rake test")

    assert_equal [%w[bundle bundle], "exec", "rake test"], kernel.command
    path = kernel.env.fetch("PATH").split(File::PATH_SEPARATOR)

    assert_equal ["/app", File.join(RUBY.gems, "bin"), RbConfig::CONFIG.fetch("bindir")], path.first(3)
    assert_equal [RUBY.gems, "/app/gems"], kernel.env.fetch("GEM_PATH").split(File::PATH_SEPARATOR)
    assert_equal File.expand_path("../lib", __dir__), kernel.env.fetch("RUBYLIB")
    refute kernel.env.key?("RUBYOPT")
    assert_equal "system", kernel.env.fetch("BUNDLE_VERSION"), "Bundler stays the one Lota's Ruby has"
  end

  def test_lota_exec_says_why_a_command_cannot_run_and_returns_the_status_env_does
    _, err, status, = lota_exec("rsepc", error: Errno::ENOENT.new("rsepc"))

    assert_equal ["lota-exec: can't run the command: No such file or directory - rsepc\n", 127], [err, status]

    _, err, status, = lota_exec("notes.txt", error: Errno::EACCES.new("notes.txt"))

    assert_equal ["lota-exec: can't run the command: Permission denied - notes.txt\n", 126], [err, status]
  end

  def test_lota_exec_prints_its_usage
    out, _, status, kernel = lota_exec("--help")

    assert_includes out, "Usage: lota-exec COMMAND"
    assert_equal [0, nil], [status, kernel.command]
    assert_equal 2, lota_exec.fetch(2)
  end
end
