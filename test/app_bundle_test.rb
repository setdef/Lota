# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/app"
require "open3"
require "tmpdir"

# The gems a game runs with in Lota's app. Each game here runs in a process
# of its own, which Bundler sets up for a Gemfile of the app's first, with
# the variables of a developer's Ruby, and the app's Ruby first on the PATH,
# all as Fledge's launcher does. Nothing here is a Fledge app, which
# .github/app_gem.sh runs. No game opens a window, and no gem server is asked
# for anything.
class AppBundleTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  # The app's program. Fledge's launcher hides GEM_HOME from the app's Ruby
  # as it starts, and nothing does here, so the Ruby's folder is named.
  PROGRAM = 'require "lota/app"; module Lota; exit App.call(ARGV, ruby: App::OwnRuby.new(folder: Gem.default_dir)); end'

  # What each game prints: the gem it asks for, whether it finds the
  # variables of the developer's Ruby, and its arguments.
  MAIN = <<~'RUBY'
    begin
      require "sample_dice"
      puts "dice #{SAMPLE_DICE}"
    rescue LoadError => e
      puts e.message
    end
    puts "the developer's variables: #{ENV.values_at('RUBYOPT', 'GEM_PATH').join.include?('developer')}"
    def Lota.load(arguments)
      puts "arguments #{arguments.inspect}"
      Lota::Event.quit(3)
    end
  RUBY

  def setup
    super
    @root = File.realpath(Dir.mktmpdir("lota-app-bundle"))
    write("app/Gemfile", "")
    write("app/Gemfile.lock", "GEM\n  specs:\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n")
    write("game/conf.rb", "def Lota.conf(t) = (t.modules.window = false)\n")
    write("game/main.rb", MAIN)
  end

  def teardown
    FileUtils.remove_entry(@root)
    super
  end

  def write(name, text)
    path = File.join(@root, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
  end

  # Writes the game's Gemfile and a lockfile for it, which has +version+ of
  # the gem sample_dice, and of Lota when +lota+ is given.
  def write_bundle(version = "1.2.0", lota: nil)
    write("game/Gemfile", %(source "https://rubygems.org"\ngem "sample_dice"\n#{%(gem "lota"\n) if lota}))
    write("game/Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n  specs:\n#{"    lota (#{lota})\n" if lota}    sample_dice (#{version})\n\n" \
      "PLATFORMS\n  ruby\n\nDEPENDENCIES\n#{"  lota\n" if lota}  sample_dice\n")
  end

  # Installs a gem in the folder +gems+, where bundle install puts one on
  # the developer's Ruby, whose GEM_HOME that is. Its file is +text+.
  def install_gem(version = "1.2.0", gems: "gems", name: "sample_dice", text: "SAMPLE_DICE = #{version.dump}\n")
    write("#{gems}/gems/#{name}-#{version}/lib/#{name}.rb", text)
    spec = Gem::Specification.new(name, version) do |gem|
      gem.summary = "A gem of Lota's tests"
      gem.authors = ["Lota's tests"]
      gem.files = ["lib/#{name}.rb"]
    end
    write("#{gems}/specifications/#{name}-#{version}.gemspec", spec.to_ruby)
  end

  # Puts a program named ruby in a folder of its own, which prints +text+,
  # and returns the folder.
  def another_ruby(text)
    if Gem.win_platform?
      write("bin/ruby.bat", "@echo off\r\necho #{text}\r\n")
    else
      write("bin/ruby", "#!/bin/sh\necho '#{text}'\n")
      File.chmod(0o755, File.join(@root, "bin/ruby"))
    end
    File.join(@root, "bin")
  end

  # Runs the app's program with +arguments+ from the test's folder, for a
  # developer whose shell finds the +ruby+ in the folder +path+, and returns
  # its standard output, standard error, and exit status.
  def lota(*, path: RbConfig::CONFIG.fetch("bindir"))
    native = File.dirname($LOADED_FEATURES.find { |feature| feature.end_with?("/lota/native.#{RbConfig::CONFIG['DLEXT']}") }, 2)
    env = ENV.keys.grep(/\ABUNDLER?_/).to_h { |name| [name, nil] }.merge(
      "BUNDLE_GEMFILE" => File.join(@root, "app/Gemfile"), "PATH" => [RbConfig::CONFIG.fetch("bindir"), path, ENV.fetch("PATH")].join(File::PATH_SEPARATOR),
      "RUBYOPT" => CoverageRecorder.rubyopt("-I/developer"), "GEM_HOME" => File.join(@root, "gems"),
      "GEM_PATH" => [Gem.dir, "/developer"].join(File::PATH_SEPARATOR)
    )
    out, err, status = Open3.capture3(env, RbConfig.ruby, "-I", native, "-I", File.join(ROOT, "lib"), "-rbundler/setup",
      "-e", PROGRAM, *, chdir: @root)
    [out, err, status.exitstatus]
  end

  def test_a_game_with_no_gemfile_has_no_gem_and_none_of_the_developers_variables
    install_gem
    out, err, status = lota("game", "--level", "2 x")

    assert_equal ["cannot load such file -- sample_dice", "the developer's variables: false", 'arguments ["--level", "2 x"]'], out.lines(chomp: true), err
    assert_equal 3, status
  end

  def test_a_game_with_a_gemfile_runs_with_the_gems_its_lockfile_has
    write_bundle
    install_gem
    install_gem("2.0.0")
    out, err, status = lota("game")

    assert_equal ["dice 1.2.0", 3], [out.lines(chomp: true).first, status], err
  end

  # Bundler says that it resolves a game's gems when the lockfile lacks this
  # computer's platform, and a game's output is read by other programs.
  def test_bundler_prints_nothing_in_a_games_output
    write_bundle
    install_gem
    FileUtils.rm(File.join(@root, "game/Gemfile.lock"))
    out, err, = lota("game")

    assert_equal "dice 1.2.0", out.lines(chomp: true).first, err
    refute_includes out + err, "Resolving"
  end

  def test_a_missing_gem_is_named_with_the_command_that_installs_it
    write_bundle
    out, err, status = lota("game")

    assert_equal ["", 1], [out, status]
    assert_equal <<~ERROR, err
      lota: Bundler can't set up the gems of #{@root}/game/Gemfile on Lota's Ruby, #{RUBY_VERSION}:
      Could not find sample_dice-1.2.0 in locally installed gems
      To install the game's gems, run bundle install in #{@root}/game.
    ERROR
    refute_path_exists File.join(@root, "gems"), "lota installs no gem"
  end

  def test_the_gems_of_another_ruby_never_reach_a_game
    write_bundle
    install_gem
    out, err, status = lota("game", path: another_ruby("ruby 3.4.13"))

    assert_equal ["", 1], [out, status]
    assert_includes err, "Could not find sample_dice-1.2.0"
    assert_includes err, "In #{@root}/game, the command ruby printed something else than Lota asked it for. A game's gems have to be"
  end

  # Bundler's own setting moves a game's gems, and needs nothing of Lota's.
  def test_a_game_that_sets_bundlers_path_runs_with_the_gems_there
    write_bundle
    write("game/.bundle/config", %(---\nBUNDLE_PATH: "vendor/bundle"\n))
    install_gem(gems: "game/vendor/bundle/ruby/#{Gem.ruby_api_version}")
    out, err, status = lota("game")

    assert_equal ["dice 1.2.0", 3], [out.lines(chomp: true).first, status], err
  end

  def test_a_game_in_a_folder_with_no_gemfile_asks_no_ruby
    _, err, status = lota("game", path: another_ruby("asked > #{@root}/asked"))

    assert_equal 3, status, err
    refute_path_exists File.join(@root, "asked")
  end

  def test_a_gemfile_for_another_ruby_is_refused_in_bundlers_words
    write("game/Gemfile", %(source "https://rubygems.org"\nruby "3.4.0"\n))
    _, err, status = lota("game")

    assert_equal 1, status
    assert_includes err, "Your Ruby version is #{RUBY_VERSION}, but your Gemfile specified 3.4.0"
    refute_includes err, "bundle install"
  end

  def test_a_game_that_locks_another_lota_is_refused
    write_bundle(lota: "0.0.9")
    _, err, status = lota("game")

    assert_equal 1, status
    assert_equal "lota: #{@root}/game/Gemfile.lock locks Lota 0.0.9, and this is Lota #{Lota::VERSION}. To run the game on the one it " \
      "locks, run bundle exec lota . in #{@root}/game. To move the game to this one, run bundle update lota there.\n", err
  end

  # A game in one file has Lota and the standard library alone.
  def test_a_game_in_one_file_never_reads_a_gemfile
    write_bundle
    write("game/roll.rb", "#{MAIN}\ndef Lota.conf(t) = (t.modules.window = false)\n")
    out, err, status = lota("game/roll.rb")

    assert_equal ["cannot load such file -- sample_dice", 3], [out.lines(chomp: true).first, status], err
    assert_nil Lota::Boot.new(nil, ["game.lota"]).folder
  end
end
