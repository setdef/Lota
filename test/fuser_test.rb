# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/fuser"
require "stringio"

# What the fuser writes for a game in one file, where it finds the app it
# builds from, and what its program says when it cannot start
# (doc/contributors/design/packaging.md, "A game in one file"). That it
# unpacks an archive, reads its conf.rb, and runs Fledge is
# test/native/fuser_run_test.rb's to prove, in a process of its own, and
# that the real fledge build --from makes an app from it, which starts
# without Ruby, is the fuser's run on a real build.
class FuserTest < Minitest::Test
  def test_the_project_names_the_app_and_gives_it_a_placeholder_identifier
    nodes = Lota::Fuser.fledge_kdl("Sample Game", "SampleGame").lines(chomp: true)

    assert_includes nodes, 'name "Sample Game"'
    assert_includes nodes, 'kind "windowed"'
    assert_includes nodes, 'identifier "com.example.SampleGame"'
  end

  def test_the_app_ships_what_the_games_own_gitignore_ignores
    assert_includes Lota::Fuser.fledge_kdl("Game", "Sample: Game").lines(chomp: true), 'ship-ignored "game/Sample_ Game" "NOTICES.txt"'
  end

  # Fledge refuses to build a setup program from an app on its default
  # runtime, whose tools have no NSIS.
  def test_the_app_asks_for_no_installer_but_a_disk_image
    assert_includes Lota::Fuser.fledge_kdl("Sample Game", "SampleGame").lines(chomp: true), 'installers "dmg"'
  end

  def test_the_app_takes_the_identifier_version_and_icon_its_developer_gives
    options = Lota::Fuser.options(identifier: "org.example.Sample", app_version: "1.2.3", icon: "art/icon")
    nodes = Lota::Fuser.fledge_kdl("Sample Game", "SampleGame", options).lines(chomp: true)

    assert_includes nodes, 'identifier "org.example.Sample"'
    assert_includes nodes, 'version "1.2.3"'
    assert_includes nodes, 'icon "game/SampleGame/art/icon"'
    refute(nodes.any? { |node| node.include?("com.example") })
  end

  # A .deb needs no tool an app on Fledge's default runtime lacks, but
  # dpkg-deb, which not every Linux computer has, so it is asked for.
  def test_the_app_asks_for_a_debian_package_when_its_developer_does
    nodes = Lota::Fuser.fledge_kdl("Sample Game", "SampleGame", Lota::Fuser.options(deb: true)).lines(chomp: true)

    assert_includes nodes, 'installers "dmg" "deb"'
  end

  def test_the_command_line_names_the_game_the_folder_and_what_the_app_is_to_be
    archive, folder, options = Lota::Fuser::CommandLine.parse([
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
    assert_equal Lota::Fuser.options(identifier: "org.example.Sample", app_version: "1.2.3", icon: "art/icon", sign: "-",
      notarize: "sample-profile", deb: true), options
  end

  def test_the_command_line_takes_a_sign_command_as_one_value
    _archive, _folder, options = Lota::Fuser::CommandLine.parse(["game.lota", "--sign-command", 'sign-it /tr "http://example.com" %1'])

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
      assert_equal "lota fuser: #{message}\n#{Lota::Fuser::CommandLine::USAGE}", err, arguments.inspect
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
    status = Lota::Fuser.main("/apps/Fuser-x86_64-linux/app", arguments, out: StringIO.new, err:)
    [status, err.string]
  end

  def test_the_app_built_from_is_the_bundle_on_macos_and_the_folder_elsewhere
    # File.expand_path, as app_folder reads the path, which on Windows puts
    # the drive in front.
    assert_equal File.expand_path("/Applications/Fuser.app"), Lota::Fuser.app_folder("/Applications/Fuser.app/Contents/Resources/app")
    assert_equal File.expand_path("/home/you/Fuser-x86_64-linux"), Lota::Fuser.app_folder("/home/you/Fuser-x86_64-linux/app")
    assert_equal File.expand_path("/home/you/Resources"), Lota::Fuser.app_folder("/home/you/Resources/app")
  end

  def test_the_program_given_no_archive_says_how_to_give_one
    err = StringIO.new

    assert_equal 1, Lota::Fuser.main("/apps/Fuser-x86_64-linux/app", [], err:)
    assert_equal "lota fuser: --build needs the game in one file to make an app of.\n#{Lota::Fuser::CommandLine::USAGE}", err.string
  end

  def test_an_archive_that_is_not_there_is_named
    Dir.mktmpdir do |folder|
      out = StringIO.new
      err = StringIO.new
      archive = File.join(folder, "Sample Game.lota")

      assert_equal 1, Lota::Fuser.main(folder, [archive], out:, err:)
      assert_empty out.string
      assert_equal "lota fuser: found no game at #{archive}.\n", err.string
    end
  end

  def test_a_fuser_without_its_notices_makes_no_app
    Dir.mktmpdir do |folder|
      archive = File.join(folder, "Sample Game.lota")
      File.write(archive, "")
      err = StringIO.new

      assert_equal 1, Lota::Fuser.main(File.join(folder, "app"), [archive], err:)
      assert_equal "lota fuser: found no notices at #{File.join(folder, 'app', 'NOTICES.txt')} to put in the app.\n", err.string
    end
  end
end
