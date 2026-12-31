# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/fuser"
require "stringio"

module Lota
  # What the fuser writes for a game in one file, where it finds Fledge, and
  # what its program says when it cannot start
  # (doc/contributors/design/packaging.md, "A game in one file"). That it
  # reads a game's conf.rb and runs Fledge is test/fuser_build_test.rb's to
  # prove, that it unpacks an archive test/native/fuser_run_test.rb's, in a
  # process of its own, and that the real Fledge makes an app from it, which
  # starts without Ruby, is the fuser's run on a real build.
  class FuserTest < Minitest::Test
    def test_the_project_names_the_app_and_gives_it_a_placeholder_identifier
      nodes = Fuser.fledge_kdl("Sample Game", "SampleGame").lines(chomp: true)

      assert_includes nodes, 'name "Sample Game"'
      assert_includes nodes, 'kind "windowed"'
      assert_includes nodes, 'identifier "com.example.SampleGame"'
    end

    def test_the_app_ships_what_the_games_own_gitignore_ignores
      assert_includes Fuser.fledge_kdl("Game", "Sample: Game").lines(chomp: true), 'ship-ignored "game/Sample_ Game" "NOTICES.txt"'
    end

    # Fledge makes the one for its system.
    def test_the_app_asks_for_the_installer_of_each_system
      assert_includes Fuser.fledge_kdl("Sample Game", "SampleGame").lines(chomp: true), 'installers "dmg" "nsis" "deb"'
    end

    def test_the_app_takes_the_identifier_version_and_icon_its_developer_gives
      options = Fuser.options(identifier: "org.example.Sample", app_version: "1.2.3", icon: "art/icon")
      nodes = Fuser.fledge_kdl("Sample Game", "SampleGame", options).lines(chomp: true)

      assert_includes nodes, 'identifier "org.example.Sample"'
      assert_includes nodes, 'version "1.2.3"'
      assert_includes nodes, 'icon "game/SampleGame/art/icon"'
      refute(nodes.any? { |node| node.include?("com.example") })
    end

    def test_the_command_line_names_the_game_the_folder_and_what_the_app_is_to_be
      archive, folder, options = Fuser::CommandLine.parse([
        "--identifier",
        "org.example.Sample",
        "game.lota",
        "--app-version=1.2.3",
        "--icon",
        "art/icon",
        "dist",
        "--sign",
        "-",
        "--notarize",
        "sample-profile",
        "--deb",
  ])

      assert_equal "game.lota", archive
      assert_equal "dist", folder
      assert_equal Fuser.options(identifier: "org.example.Sample", app_version: "1.2.3", icon: "art/icon", sign: "-",
        notarize: "sample-profile"), options
    end

    # Lota 0.9's sharing guide has a CI job that gives --deb to whichever
    # fuser is the newest.
    def test_the_command_line_takes_the_deb_option_of_earlier_releases_and_changes_nothing
      *_, options = Fuser::CommandLine.parse(["game.lota", "--deb"])

      assert_equal Fuser.options, options
      refute_includes Fuser::CommandLine::USAGE, "--deb"
    end

    # The sharing guide's CI job looks for these words, to stop a fuser that
    # is too old for it.
    def test_the_usage_has_the_words_that_the_guides_job_looks_for
      words = File.read(File.expand_path("../doc/guide/sharing.md", __dir__))[/case "\$usage" in\n\s*\*"([^"]+)"\*\)/, 1]

      refute_nil words
      assert_includes Fuser::CommandLine::USAGE, words
    end

    def test_the_command_line_takes_a_sign_command_as_one_value
      _archive, _folder, options = Fuser::CommandLine.parse(["game.lota", "--sign-command", 'sign-it /tr "http://example.com" %1'])

      assert_equal 'sign-it /tr "http://example.com" %1', options.sign_command
    end

    def test_the_program_given_a_line_it_cannot_read_says_what_it_takes
      {
        ["game.lota", "--sing", "Me"] => "invalid option: --sing",
        ["game.lota", "--sig", "Me"] => "invalid option: --sig",
        ["game.lota", "--sign"] => "missing argument: --sign",
        ["game.lota", "--identifier="] => "--identifier needs a value",
        ["game.lota", "dist", "more"] => "takes one game in one file and one folder, but got more",
      }.each do |arguments, message|
        status, err = main(arguments)

        assert_equal 1, status, arguments.inspect
        assert_equal "lota fuser: #{message}\n#{Fuser::CommandLine::USAGE}", err, arguments.inspect
      end
    end

    def test_signing_options_fledge_refuses_together_are_refused_before_the_game_is_read
      {
        ["--sign", "-", "--sign-command", "sign-it %1"] => "--sign and --sign-command each sign the app; give one of them",
        ["--notarize", "sample-profile"] => "--notarize needs --sign IDENTITY, the Developer ID Application identity Apple notarizes",
      }.each do |arguments, message|
        status, err = main(["no such game.lota", *arguments])

        assert_equal 1, status, arguments.inspect
        assert_equal "lota fuser: #{message}\n", err, arguments.inspect
      end
    end

    # The status and standard error of the fuser's program given +arguments+.
    private def main(arguments)
      err = StringIO.new
      status = Fuser.main("/apps/Fuser-x86_64-linux/app", arguments, out: StringIO.new, err:)
      [status, err.string]
    end

    def test_the_fuser_runs_the_fledge_in_the_tools_folder_beside_its_app_folder
      # File.expand_path, as fledge_program reads the path, which on Windows
      # puts the drive in front.
      assert_equal File.expand_path("/Applications/Fuser.app/Contents/Resources/tools/fledge/fledge"),
        Fuser.fledge_program("/Applications/Fuser.app/Contents/Resources/app", windows: false)
      assert_equal File.expand_path("/apps/Fuser-x64-mingw-ucrt/tools/fledge/fledge.exe"),
        Fuser.fledge_program("/apps/Fuser-x64-mingw-ucrt/app", windows: true)
    end

    def test_the_program_given_no_archive_says_how_to_give_one
      err = StringIO.new

      assert_equal 1, Fuser.main("/apps/Fuser-x86_64-linux/app", [], err:)
      assert_equal "lota fuser: --build needs the game in one file to make an app of.\n#{Fuser::CommandLine::USAGE}", err.string
    end

    def test_an_archive_that_is_not_there_is_named
      Dir.mktmpdir do |folder|
        out = StringIO.new
        err = StringIO.new
        archive = File.join(folder, "Sample Game.lota")

        assert_equal 1, Fuser.main(folder, [archive], out:, err:)
        assert_empty out.string
        assert_equal "lota fuser: found no game at #{archive}.\n", err.string
      end
    end

    def test_a_fuser_without_its_notices_makes_no_app
      Dir.mktmpdir do |folder|
        archive = File.join(folder, "Sample Game.lota")
        File.write(archive, "")
        err = StringIO.new

        assert_equal 1, Fuser.main(File.join(folder, "app"), [archive], err:)
        assert_equal "lota fuser: found no notices at #{File.join(folder, 'app', 'NOTICES.txt')} to put in the app.\n", err.string
      end
    end
  end
end
