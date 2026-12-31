# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "digest"
require "fileutils"
require "lota/fuser"
require "tmpdir"

module Lota
  # Which gems the fuser finds that a game needs, what it says of a game
  # whose gems it can't get, and what it writes for one whose gems it can
  # (doc/contributors/design/packaging.md, "A game with gems"). That the
  # program does so on an archive is test/native/fuser_run_test.rb's to
  # prove.
  class FuserGemsTest < Minitest::Test
    PLATFORM = "x86_64-linux-gnu"

    LOCKFILE = <<~LOCK
      GEM
        remote: https://rubygems.org/
        specs:
          rainbow (3.0.0)

      PLATFORMS
        arm64-darwin
        x86_64-linux-gnu

      DEPENDENCIES
        rainbow

      CHECKSUMS
        rainbow (3.0.0) sha256=13ce4ffc3c94fb7a842117ecabdcdc5ff7fa27bec15ea44137b9f9abe575622d

      BUNDLED WITH
        4.1.4
    LOCK

    # Bundler's settings of whoever runs the tests stay out of them.
    SETTINGS = %w[BUNDLE_WITH BUNDLE_WITHOUT BUNDLE_APP_CONFIG BUNDLE_CONFIG BUNDLE_USER_CONFIG BUNDLE_USER_HOME].freeze

    def setup
      super
      @game = Dir.mktmpdir("lota-fuser-gems")
      @settings = SETTINGS.to_h { |name| [name, ENV.delete(name)] }
      ENV["BUNDLE_USER_CONFIG"] = File.join(@game, "none")
    end

    def teardown
      ENV.update(@settings)
      FileUtils.remove_entry(@game)
      super
    end

    def write(name, text)
      path = File.join(@game, name)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
    end

    # The gems of a game whose Gemfile is +gemfile+, on a computer with Git
    # if +git+.
    def gems(gemfile, lockfile: LOCKFILE, platform: PLATFORM, git: false)
      write("Gemfile", gemfile)
      write("Gemfile.lock", lockfile) if lockfile
      computer = Fuse::Git.new(platform)
      computer.define_singleton_method(:there?) { git }
      Fuser::Gems.new(@game, "Sample Game.lota", platform:, git: computer)
    end

    def refusal(...)
      assert_raises(Fuser::Error) { gems(...).check }.message
    end

    RAINBOW = %(source "https://rubygems.org"\ngem "rainbow"\n)

    def test_a_game_needs_the_gems_its_gemfile_asks_for_but_for_lota
      assert_equal ["rainbow"], gems(%(#{RAINBOW}gem "lota"\n)).names
    end

    def test_a_game_that_lists_only_tools_needs_no_gems_and_no_lockfile
      found = gems(%(source "https://rubygems.org"\ngroup(:test) { gem "minitest" }\ngem "lota"\n), lockfile: nil)
      found.check

      assert_empty found.names
    end

    def test_a_gem_for_another_platform_is_not_needed
      assert_empty gems(%(gem "rainbow", install_if: false\n)).names
    end

    def test_bundlers_settings_for_the_game_choose_the_groups
      write(".bundle/config", %(---\nBUNDLE_WITH: "sound:extra"\nBUNDLE_WITHOUT: "default:extra"\n))
      found = gems(%(#{RAINBOW}gem "loud", group: :sound\ngem "more", group: :extra\ngem "tool", group: :test\n))

      assert_equal %w[loud more], found.names
    end

    def test_a_game_with_all_it_needs_is_not_refused
      assert_nil gems(RAINBOW).check
    end

    def test_a_game_with_no_lockfile_is_refused_with_what_to_run
      assert_equal "Sample Game.lota has a Gemfile and no Gemfile.lock, so the fuser can't tell which versions of its gems (rainbow) " \
        "the game runs with.\nIn the game's folder, run bundle install. Then make Sample Game.lota again, with Gemfile.lock in it.",
        refusal(RAINBOW, lockfile: nil)
    end

    def test_a_lockfile_without_this_platform_is_refused_with_what_to_run
      assert_equal "Sample Game.lota's Gemfile.lock doesn't lock the game's gems (rainbow) for this computer's platform, " \
        "x64-mingw-ucrt.\nIn the game's folder, run bundle lock --add-platform x64-mingw-ucrt. Then make Sample Game.lota again.",
        refusal(RAINBOW, platform: "x64-mingw-ucrt")
    end

    # Even with no other gem, since the game was made with that one.
    def test_a_game_made_with_another_lota_is_refused_with_both_ways_out
      lockfile = LOCKFILE.sub("    rainbow (3.0.0)\n", "    lota (0.0.9-arm64-darwin)\n    lota (0.0.9-x86_64-linux-gnu)\n")

      assert_equal "Sample Game.lota's Gemfile.lock locks Lota 0.0.9, and this fuser makes apps with Lota #{VERSION}.\nUse the fuser of " \
        "Lota 0.0.9, from https://github.com/setdef/Lota/releases, or move the game to Lota #{VERSION}: in its folder, run bundle " \
        "update lota. Then make Sample Game.lota again.", refusal(%(gem "lota"\n), lockfile:)
    end

    def test_a_game_for_another_ruby_is_refused_with_the_line_to_write
      assert_equal "Sample Game.lota's Gemfile asks for Ruby 3.4.1, and an app runs on Ruby #{RUBY_VERSION}.\nIn the Gemfile, write ruby " \
        "\"~> #{RUBY_VERSION}\", and run bundle install in the game's folder. Then make Sample Game.lota again.",
        refusal(%(ruby "3.4.1"\n#{RAINBOW}))
      assert_nil gems(%(ruby "~> #{RUBY_VERSION}"\n#{RAINBOW})).check
    end

    # Its app would hold no Lota.
    def test_a_lota_in_a_group_that_stays_out_is_refused
      assert_equal "Sample Game.lota's Gemfile has gem \"lota\" in a group that the app doesn't get.\nDelete that line, since every app has " \
        "Lota, or move it out of the group, and run bundle install in the game's folder. Then make Sample Game.lota again.",
        refusal(%(#{RAINBOW}gem "lota", group: :development\n))
      assert_nil gems(%(#{RAINBOW}gem "lota"\n)).check
    end

    GIT_LOCKFILE = "GIT\n  remote: https://example.com/dice.git\n  revision: #{'ab' * 20}\n  specs:\n    dice (1.0.0)\n      rainbow\n\n#{LOCKFILE}".freeze

    def test_a_gem_from_git_is_refused_where_there_is_no_git
      {
        PLATFORM => "it from https://git-scm.com",
        "arm64-darwin" => "Apple's command line tools, which have it: xcode-select --install",
      }.each do |platform, install|
        assert_equal "Sample Game.lota's Gemfile takes dice from Git, and this computer has no Git.\nInstall #{install}. Then give Sample " \
          "Game.lota to the fuser again.", refusal(RAINBOW, lockfile: GIT_LOCKFILE, platform:)
      end
    end

    def test_a_gem_from_git_is_taken_where_there_is_git
      assert_nil gems(RAINBOW, lockfile: GIT_LOCKFILE, git: true).check
    end

    def test_a_gemfile_that_bundler_cannot_read_is_refused_with_what_bundler_says
      message = refusal(%(ruby file: ".ruby-version"\n))

      assert message.start_with?("Bundler can't read Sample Game.lota's Gemfile:\n"), message
      assert_includes message, "Could not find version file .ruby-version"
      assert message.end_with?("\nFix that in the game's folder. Then make Sample Game.lota again, with each file that its Gemfile reads in " \
        "it."), message
    end

    def test_what_uses_the_network_is_said_with_the_gems_it_is_for
      assert_equal "Sample Game.lota uses gems (rainbow). Bundler and Fledge get them over the network, from where its Gemfile.lock says.",
        gems(RAINBOW).announcement
    end

    # Bundler's own settings for the game choose what ships, and nothing else
    # of them reaches the build.
    def test_the_project_gets_the_games_gems_lockfile_and_groups
      write(".bundle/config", %(---\nBUNDLE_WITH: "sound"\nBUNDLE_MIRROR__ALL: "https://example.com"\n))
      write("vendor/cache/rainbow-3.0.0.gem", "rainbow")
      write("vendor/cache/lota-#{VERSION}-#{PLATFORM}.gem", "the gem developers install")
      Dir.mktmpdir do |project|
        gems(RAINBOW).write(project, at: "game/SampleGame")
        read = -> (name) { File.read(File.join(project, name)) }

        assert_equal %(# Written by the Lota fuser.\neval_gemfile "game/SampleGame/Gemfile"\n\ngem "lota", "#{VERSION}"\n), read.call("Gemfile")
        assert_equal LOCKFILE, read.call("Gemfile.lock")
        assert_equal %(---\nBUNDLE_WITHOUT: ""\nBUNDLE_WITH: "sound"\n), read.call(".bundle/config")
        assert_equal ["rainbow-3.0.0.gem"], Dir.children(File.join(project, "vendor/cache"))
      end
    end

    def test_the_project_is_locked_for_this_computer_alone
      commands = []
      gems(RAINBOW).lock do |words|
        commands << words
        0
      end

      assert_equal [%w[lock --remove-platform arm64-darwin], ["lock", "--add-platform", PLATFORM, "--add-checksums"]], commands
    end

    # What Bundler ended with, to what the person reads of it.
    LOCK_FAILURES = {
      17 => "the game's gems (rainbow) come over the network, and Bundler couldn't reach a server that has them.\nConnect this computer to " \
        "the network. Then give Sample Game.lota to the fuser again.",
      7 => "Bundler couldn't lock the game's gems (rainbow), and says above why.\nWhen bundle install fails in the game's folder too, fix " \
        "that there, and make Sample Game.lota again.",
    }.freeze

    def test_a_lock_that_fails_says_whether_it_was_the_network
      LOCK_FAILURES.each do |status, message|
        asked = 0
        error = assert_raises(Fuser::Error) do
          gems(RAINBOW).lock do
            asked += 1
            status
          end
        end

        assert_equal [message, 1], [error.message, asked]
      end
    end

    # The fuser has none of the game's gems as it reads conf.rb, and the app
    # has them.
    def test_a_conf_that_may_need_a_gem_is_refused_with_where_to_require_it
      error = assert_raises(Fuser::Error) { gems(RAINBOW).check_conf(LoadError.new("cannot load such file -- rainbow")) }

      assert_equal "Sample Game.lota's conf.rb raised LoadError: cannot load such file -- rainbow\nThe fuser reads conf.rb for the app's " \
        "name, and doesn't have the game's gems (rainbow) then. If conf.rb needs one of them, require it in main.rb instead, and make " \
        "Sample Game.lota again.", error.message
      assert_nil gems(RAINBOW).check_conf(RuntimeError.new("not today"))
    end
  end
end
