# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../fuser_fixture"
require_relative "../zip_writer"
require "tmpdir"
require "lota/fuse"
require "lota/fuser"

module Lota
  # The fuser unpacks a game in one file through the engine's filesystem,
  # and runs its conf.rb from there (doc/contributors/design/packaging.md, "A
  # game in one file"). Each test runs Lota::Fuser in a Ruby of its own,
  # since the filesystem takes one source in a process. What the fuser makes
  # of the unpacked game is test/fuser_build_test.rb's to prove, and the real
  # build is the fuser's run on a build of its own.
  class FuserRunTest < Minitest::Test
    include NativeHelper

    GAME = FuserFixture::GAME

    # Runs Lota::Fuser on an archive of +entries+ in a Ruby of its own, with
    # the fake fledge, and returns what that Ruby printed, its status, what
    # the fake recorded (or nil), and the folder it all is in. The fuser runs
    # Fledge in its app's bundle, so that Ruby has a bundle of its own, of no
    # gems: one that sets up on a computer that has not installed this
    # repository's, as when these tests run without Bundler. It names its
    # lockfile too, since Bundler hands a child this repository's, and its
    # settings: a run that froze this repository's bundle, as CI's does, would
    # refuse to lock an empty one.
    def fuse(entries, first: "")
      Dir.mktmpdir("lota-fuser-run") do |folder|
        archive = File.join(folder, "Sample Game.lota")
        entries.is_a?(String) ? File.write(archive, entries) : ZipWriter.write(archive, entries)
        fuser = FuserFixture.new(folder)
        gemfile = File.join(folder, "Gemfile")
        File.write(gemfile, "")
        script = <<~RUBY
          require "lota"
          require "lota/fuser"
          module Lota
            #{first}
            begin
              puts Fuser.new(#{archive.dump}, entry: #{fuser.entry.dump}, out: #{fuser.out.dump}, fledge: #{fuser.fledge.inspect},
                gem_file: #{fuser.gem_file.dump}).call
            rescue Fuser::Error => e
              puts "Error: \#{e.message}"
            end
          end
        RUBY
        environment = { "BUNDLE_GEMFILE" => gemfile, "BUNDLE_LOCKFILE" => "#{gemfile}.lock", "BUNDLE_APP_CONFIG" => folder, "BUNDLE_FROZEN" => "false" }
        output, status = ruby_of_its_own("-e", script, environment:)
        yield output, status, fuser.record, folder
      end
    end

    def test_the_project_holds_the_game_named_for_its_identity_and_what_starts_it
      fuse(GAME) do |output, status, record, folder|
        assert_predicate status, :success?, output
        refute_nil record, output
        files = record.fetch("files")

        game = %w[conf.rb lib/helper.rb main.rb].map { |path| "game/SampleGame/#{path}" }

        assert_equal ["Gemfile", "Gemfile.lock", "NOTICES.txt", "fledge.kdl", *game, "main.rb", FuserFixture::CACHED_GEM], files.keys
        assert_equal GAME["conf.rb"], files["game/SampleGame/conf.rb"]
        assert_equal GAME["lib/helper.rb"], files["game/SampleGame/lib/helper.rb"]
        assert_equal Fuse.entry_script("SampleGame"), files["main.rb"]
        assert_equal FuserFixture::FUSER, files.slice(*FuserFixture::FUSER.keys)
        assert_equal "Lota's gem", files[FuserFixture::CACHED_GEM]
        nodes = files["fledge.kdl"].lines(chomp: true)

        assert_includes nodes, 'name "Sample Game: Deluxe"'
        assert_includes nodes, 'identifier "com.example.SampleGame"'
        assert_includes nodes, 'kind "windowed"'
        assert_includes output, "#{File.join(folder, 'out', 'Sample Game-x86_64-linux.tar.gz')}\n"
      end
    end

    def test_an_archive_lota_refuses_makes_no_app
      fuse(GAME.merge("lib/native.so" => "ELF")) do |output, status, record, folder|
        assert_predicate status, :success?, output
        assert_nil record
        assert_includes output, "Error: Cannot play the game in '#{File.join(folder, 'Sample Game.lota')}': its entry \"lib/native.so\" is " \
          "native code"
      end
    end

    def test_a_file_that_is_no_zip_makes_no_app
      fuse("not a zip") do |output, _status, record, folder|
        assert_nil record
        assert_includes output, "Error: #{File.join(folder, 'Sample Game.lota')} is not a game in one file: it cannot be read as a zip."
      end
    end

    # LÖVE's require finds a file of the game's own from conf.lua, so the
    # fuser reads a conf.rb that requires one.
    def test_a_conf_that_requires_a_file_of_its_game_names_the_app
      conf = "require \"lib/settings\"\ndef Lota.conf(t) = (t.identity = IDENTITY)\n"
      fuse(GAME.merge("conf.rb" => conf, "lib/settings.rb" => "IDENTITY = \"Settled\"\n")) do |output, _status, record, _folder|
        refute_nil record, output
        nodes = record.fetch("files")["fledge.kdl"].lines(chomp: true)

        assert_includes nodes, 'identifier "com.example.Settled"'
      end
    end

    # A program that has opened Lota's filesystem already makes the app too.
    def test_a_filesystem_already_open_is_used_as_it_is
      first = "Native::Filesystem.open\nNative::Filesystem.init($PROGRAM_NAME)\n"
      fuse(GAME, first:) do |output, _status, record, _folder|
        refute_nil record, output
      end
    end
  end
end
