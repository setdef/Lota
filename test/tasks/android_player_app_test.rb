# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require "tmpdir"
require_relative "../../tasks/android_player_app"

# AndroidPlayerApp (rake android:player) writes the phone project of Lota's
# app for Android. Building it, and opening a .lota with it, is
# .github/workflows/phones.yml's, on an emulator.
class AndroidPlayerAppTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def setup
    super
    @out = Dir.mktmpdir("lota-android-player-test")
    # The clone stands in for the folder of its gem's files.
    @app = AndroidPlayerApp.new(root: ROOT, gem_folder: ROOT, out: @out, version: "1.2.3", rice: "/gems/rice")
  end

  def teardown
    FileUtils.remove_entry(@out)
    super
  end

  def project(file)
    File.read(File.join(@app.project, file))
  end

  # The activity in the manifest at +path+, without its comments.
  def activity(path)
    File.read(path).gsub(/<!--.*?-->/m, "")[%r{<activity\b.*</activity>}m]
  end

  def written
    activity(File.join(@app.project, "host/src/main/AndroidManifest.xml"))
  end

  def test_the_project_runs_the_desktop_apps_program_and_holds_no_game
    @app.write

    assert_equal PlayerApp::ENTRY_SCRIPT, project("main.rb")
    assert_equal %w[Gemfile fledge.kdl host main.rb], Dir.children(@app.project).sort
  end

  def test_the_app_is_lotas_and_carries_the_version_of_its_gem
    @app.write

    assert_equal %(name "Lota"\nidentifier "org.setdef.lota"\nversion "1.2.3"\nandroid {\n    host "host"\n}\n),
      project("fledge.kdl")
  end

  def test_fledge_runs_from_a_gemfile_outside_the_app
    @app.write

    refute_includes project("Gemfile"), "fledge"
    assert_includes project("Gemfile"), %(gem "lota", path: #{ROOT.dump})
    assert_includes File.read(File.join(@app.tools, "Gemfile")), %(gem "fledge", "#{Lota::Fuse.fledge_version}")
  end

  # What a game's host has, the app's has too, and a game's opens no file.
  def test_the_apps_activity_opens_what_android_gives_it_and_a_games_does_not
    game = activity(File.join(ROOT, "ext/lota/phone/host/android/src/main/AndroidManifest.xml"))
    @app.write

    assert_equal 1, game.scan("<intent-filter>").length
    assert_equal 3, written.scan("<intent-filter>").length
    assert_includes written, %(android:name="org.setdef.fledge.host.PlayerActivity")
    assert_equal game[/android:configChanges="[^"]*"/], written[/android:configChanges="[^"]*"/]
    assert_includes written, "android.intent.action.MAIN"
    assert File.file?(File.join(@app.project, "host/src/main/java/org/setdef/fledge/host/PlayerActivity.java"))
    assert File.file?(File.join(@app.project, "host/src/main/java/org/setdef/fledge/host/MainActivity.java"))
  end

  # A file manager, a download, or a message gives a .lota as a content://
  # URI of the type Android gives a file whose extension it does not know.
  def test_android_offers_the_app_for_a_file_of_a_type_it_does_not_know
    @app.write
    view = written.scan(%r{<intent-filter>.*?</intent-filter>}m).find { |filter| filter.include?("action.VIEW") }

    [
      "android.intent.category.DEFAULT",
      "android.intent.category.BROWSABLE",
      'android:scheme="content"',
      'android:mimeType="application/octet-stream"',
].each { |part| assert_includes view, part }
  end

  def test_a_host_with_no_activity_to_replace_is_refused
    Dir.mktmpdir do |gem|
      FileUtils.mkdir_p(File.join(gem, "ext/lota/phone/host/android/src/main/java/org/setdef/fledge/host"))
      File.write(File.join(gem, "ext/lota/phone/host/android/src/main/AndroidManifest.xml"), "<manifest/>")
      app = AndroidPlayerApp.new(root: ROOT, gem_folder: gem, out: @out, version: "1.2.3", rice: "/gems/rice")

      assert_raises(AndroidPlayerApp::Failure) { app.write }
    end
  end

  def test_the_app_is_built_from_the_clones_engine_and_dependencies
    ran = [] #: Array[[String, Array[String]]]
    apks = @app.build { |folder, command| ran << [folder, command] }

    assert_empty apks
    assert_equal ["--with-lota-source=#{ROOT} --with-lota-android-deps=#{ROOT}/tmp/android/deps --with-rice-dir=/gems/rice"],
      ran.first.last.last(1)
    assert_equal %w[./gradlew --no-daemon assembleDebug assembleRelease], ran.last.last
  end

  def test_a_command_that_fails_stops_the_build
    error = assert_raises(AndroidPlayerApp::Failure) { @app.build { false } }

    assert_includes error.message, "bundle config"
  end
end
