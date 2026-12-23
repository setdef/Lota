# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "player_app"

# Builds Lota's app for Android (rake android:player), which plays a .lota
# that Android opens it with and shows the no-game screen opened by itself,
# as the desktops' app does (PlayerApp). It is a Fledge phone project, built
# as doc/guide/phones.md builds a game's, with LÖVE's engine from this
# clone's vendor/love, and with PlayerApp's program in the place of a
# game's.
#
# A game's app must open no file, so the app's host is Lota's Android host
# with two things of the app's own (tasks/player_android): PlayerActivity,
# and what Android may open it with, added to the host's manifest.
class AndroidPlayerApp
  # Raised when the app cannot be built.
  class Failure < StandardError; end

  # The activity of the host's manifest, and the app's in its place.
  ACTIVITY = 'android:name="org.setdef.fledge.host.MainActivity"'
  PLAYER_ACTIVITY = 'android:name="org.setdef.fledge.host.PlayerActivity"'

  # Where the app's own host files are in the clone.
  OWN = "tasks/player_android"

  # [root] The clone.
  # [gem_folder] The folder of the files Lota's gem packages (PhoneGem).
  # [out] The folder to write the project, and Fledge's Gemfile, in.
  # [version] The version of Lota the gem holds, which the app carries.
  # [rice] The rice gem's folder, which Fledge's extension build needs.
  def initialize(root:, gem_folder:, out:, version:, rice:)
    @root = File.expand_path(root)
    @gem_folder = File.expand_path(gem_folder, @root)
    @out = File.expand_path(out, @root)
    @version = version
    @rice = rice
  end

  # The phone project's folder.
  def project
    File.join(@out, "project")
  end

  # The folder of the Gemfile Fledge runs from, outside the project, so the
  # app holds none of Fledge's files, as a desktop's does not.
  def tools
    File.join(@out, "tools")
  end

  # The Gradle project fledge android project writes.
  def gradle
    File.join(project, "dist", "#{PlayerApp::NAME}-android")
  end

  # Writes the project and Fledge's Gemfile in place of any earlier ones.
  def write
    FileUtils.rm_rf([project, tools])
    FileUtils.mkdir_p([project, tools])
    File.write(File.join(project, "main.rb"), PlayerApp::ENTRY_SCRIPT)
    File.write(File.join(project, "Gemfile"), gemfile(%(gem "lota", path: #{@gem_folder.dump})))
    File.write(File.join(tools, "Gemfile"),
      gemfile(%(gem "fledge", git: "#{Lota::Fuse::FLEDGE_GIT}", ref: "#{Lota::Fuse.fledge_ref}")))
    File.write(File.join(project, "fledge.kdl"), fledge_kdl)
    write_host
  end

  # What builds the app once it is written: each command, after the folder
  # it runs in.
  def commands
    options = "--with-lota-source=#{@root} --with-lota-android-deps=#{File.join(@root, 'tmp/android/deps')} " \
      "--with-rice-dir=#{@rice}"
    [
      [project, %W[bundle config set --local build.lota #{options}]],
      [project, %w[bundle lock --add-platform ruby]],
      [project, %w[bundle install]],
      [tools, %w[bundle install]],
      [tools, %W[bundle exec fledge android project --out #{File.join(project, 'dist')} #{project}]],
      [gradle, %w[./gradlew --no-daemon assembleDebug assembleRelease]],
    ]
  end

  # Runs #commands, each with the block, which returns whether it
  # succeeded, and returns the APKs Gradle wrote: the debug one, signed with
  # the Android SDK's debug key, and the release one, which is unsigned.
  def build
    commands.each do |folder, command|
      raise Failure, "#{command.join(' ')} failed in #{folder}; it says above why." unless yield(folder, command)
    end
    Dir[File.join(gradle, "build/outputs/apk/**/*.apk")]
  end

  private def gemfile(line)
    <<~RUBY
      # frozen_string_literal: true

      # Written by AndroidPlayerApp (tasks/android_player_app.rb).
      source "https://rubygems.org"

      #{line}
    RUBY
  end

  private def fledge_kdl
    <<~KDL
      name "#{PlayerApp::NAME}"
      identifier "#{PlayerApp::IDENTIFIER}"
      version "#{@version}"
      android {
          host "host"
      }
    KDL
  end

  private def write_host
    host = File.join(project, "host")
    FileUtils.cp_r(File.join(@gem_folder, "ext/lota/phone/host/android"), host)
    FileUtils.cp(File.join(@root, OWN, "PlayerActivity.java"), File.join(host, "src/main/java/org/setdef/fledge/host"))
    manifest = File.join(host, "src/main/AndroidManifest.xml")
    File.write(manifest, player_manifest(File.read(manifest)))
  end

  # The game host's manifest +text+, with PlayerActivity as its activity and
  # what Android may open it with.
  private def player_manifest(text)
    filters = File.read(File.join(@root, OWN, "intent_filters.xml"))[%r{<filters>\n(.*)</filters>}m, 1]
    closing = text[%r{^ *</activity>}]
    raise Failure, "the Android host's manifest has no #{ACTIVITY}" unless closing && text.include?(ACTIVITY)

    text.sub(ACTIVITY, PLAYER_ACTIVITY).sub(closing) { "#{filters.gsub(/^(?=.)/, '    ' * 2)}#{closing}" }
  end
end
