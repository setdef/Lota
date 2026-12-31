# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../zip_writer"
require "json"
require "tmpdir"
require "lota/fuse"
require "lota/fuser"

module Lota
  # The fuser makes a game in one file into an app: it unpacks the archive
  # through the engine's filesystem, reads its conf.rb, writes the project
  # lota fuse would write for its folder, and runs fledge build on it
  # (doc/contributors/design/packaging.md, "A game in one file"). Each test
  # runs Lota::Fuser in a Ruby of its own, since the filesystem takes one
  # source in a process. A fuser is an app Fledge built, and Fledge builds
  # for minutes, so a fake fledge stands in for it here: it records its
  # arguments, the files of its cache, and
  # every file of the project as written, and prints a path, as Fledge
  # prints each file it writes. The real build is the fuser's run on a
  # build of its own.
  class FuserRunTest < Minitest::Test
    include NativeHelper

    # A game whose conf.rb names it and sets its identity, with a file in a
    # folder of its own.
    GAME = {
      "conf.rb" => "def Lota.conf(t)\n  t.window.title = \"Sample Game: Deluxe\"\n  t.identity = \"SampleGame\"\nend\n",
      "main.rb" => "require_relative \"lib/helper\"\n",
      "lib" => :directory,
      "lib/helper.rb" => "HELPER = true\n",
    }.freeze

    # What the fuser has beside its entry script that the new app gets too.
    FUSER = {
      "Gemfile" => "gem \"lota\"\n",
      "Gemfile.lock" => "lota (1.2.3) sha256=ab\n",
      "NOTICES.txt" => "Lota's notices\n",
    }.freeze

    # Where the project has the fuser's Lota gem.
    CACHED_GEM = "vendor/cache/lota-1.2.3-x86_64-linux-gnu.gem"

    # The fake fledge: records what it was given in the file FUSER_RECORD
    # names and prints the path of an archive in its --out folder, or exits
    # with FUSER_FAIL's status.
    FAKE_FLEDGE = <<~RUBY
      require "json"
      project = ARGV.last
      read = lambda do |folder|
        files = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).reject { |path| File.directory?(File.join(folder, path)) }
        files.sort.to_h { |path| [path, File.read(File.join(folder, path))] }
      end
      File.write(ENV.fetch("FUSER_RECORD"), JSON.dump("arguments" => ARGV, "cache" => read.call(ENV.fetch("XDG_CACHE_HOME")),
        "files" => read.call(project)))
      warn "fledge build: what Fledge says"
      exit Integer(ENV["FUSER_FAIL"]) if ENV["FUSER_FAIL"]
      puts File.join(ARGV[ARGV.index("--out") + 1], "Sample Game-x86_64-linux.tar.gz")
    RUBY

    # Runs Lota::Fuser on an archive of +entries+, named +name+, in a Ruby of
    # its own, with the fake fledge, and returns what that Ruby printed, its
    # status, what the fake recorded (or nil), and the folders it used. The
    # fuser runs Fledge in its app's bundle, so that Ruby has a bundle of its
    # own, of no gems: one that sets up on a computer that has not installed
    # this repository's, as when these tests run without Bundler. It names
    # its lockfile too, since Bundler hands a child this repository's, and
    # its settings: a run that froze this repository's bundle, as CI's does,
    # would refuse to lock an empty one.
    def fuse(entries, name: "Sample Game.lota", environment: {}, program: nil, first: "")
      Dir.mktmpdir("lota-fuser-run") do |folder|
        archive = File.join(folder, name)
        entries.is_a?(String) ? File.write(archive, entries) : ZipWriter.write(archive, entries)
        entry = File.join(folder, "Fuser-x86_64-linux", "app")
        FUSER.merge("downloads/v1.2.3/SHA256SUMS" => "sums\n").each do |path, text|
          FileUtils.mkdir_p(File.dirname(File.join(entry, path)))
          File.write(File.join(entry, path), text)
        end
        gem_file = File.join(folder, "lota-1.2.3-x86_64-linux-gnu.gem")
        File.write(gem_file, "Lota's gem")
        fake = File.join(folder, "fledge")
        File.write(fake, FAKE_FLEDGE)
        record = File.join(folder, "record.json")
        out = File.join(folder, "out")
        gemfile = File.join(folder, "Gemfile")
        File.write(gemfile, "")
        call = <<~RUBY
          fuser = Fuser.new(#{archive.dump}, entry: #{entry.dump}, out: #{out.dump}, fledge: [RbConfig.ruby, #{fake.dump}],
            gem_file: #{gem_file.dump})
          begin
            puts fuser.call
            puts "lota fuser: \#{fuser.warning}" if fuser.warning
          rescue Fuser::Error => e
            puts "Error: \#{e.message}"
          end
        RUBY
        if program
          call = "exit Fuser.main(#{entry.dump}, #{[archive, out, *program].inspect}, fledge: [RbConfig.ruby, #{fake.dump}], " \
            "gem_file: #{gem_file.dump})\n"
        end
        script = "require \"lota\"\nrequire \"lota/fuser\"\nmodule Lota\n#{first}#{call}end\n"
        bundle = { "BUNDLE_GEMFILE" => gemfile, "BUNDLE_LOCKFILE" => "#{gemfile}.lock", "BUNDLE_APP_CONFIG" => folder, "BUNDLE_FROZEN" => "false" }
        output, status = ruby_of_its_own("-e", script, environment: { "FUSER_RECORD" => record, **bundle, **environment })
        yield output, status, File.file?(record) ? JSON.parse(File.read(record)) : nil, folder
      end
    end

    def test_the_project_holds_the_game_named_for_its_identity_and_what_starts_it
      fuse(GAME) do |output, status, record, folder|
        assert_predicate status, :success?, output
        refute_nil record, output
        files = record.fetch("files")

        game = %w[conf.rb lib/helper.rb main.rb].map { |path| "game/SampleGame/#{path}" }

        assert_equal ["Gemfile", "Gemfile.lock", "NOTICES.txt", "fledge.kdl", *game, "main.rb", CACHED_GEM], files.keys
        assert_equal GAME["conf.rb"], files["game/SampleGame/conf.rb"]
        assert_equal GAME["lib/helper.rb"], files["game/SampleGame/lib/helper.rb"]
        assert_equal Fuse.entry_script("SampleGame"), files["main.rb"]
        assert_equal FUSER, files.slice(*FUSER.keys)
        assert_equal "Lota's gem", files[CACHED_GEM]
        nodes = files["fledge.kdl"].lines(chomp: true)

        assert_includes nodes, 'name "Sample Game: Deluxe"'
        assert_includes nodes, 'identifier "com.example.SampleGame"'
        assert_includes nodes, 'kind "windowed"'
        assert_includes output, "#{File.join(folder, 'out', 'Sample Game-x86_64-linux.tar.gz')}\n"
      end
    end

    # Fledge would download a runtime, and keep it in the person's cache.
    def test_fledge_builds_into_the_out_folder_with_the_fusers_downloads_as_its_cache
      fuse(GAME) do |output, _status, record, folder|
        refute_nil record, output
        arguments = record.fetch("arguments")

        assert_equal ["build", "--out", File.join(folder, "out")], arguments[0, 3]
        assert_equal "project", File.basename(arguments.last)
        assert_equal({ "fledge/runtimes/v1.2.3/SHA256SUMS" => "sums\n" }, record.fetch("cache"))
        assert_includes output, "fledge build: what Fledge says"
      end
    end

    # The program's own command line, as CI runs it, to the project Fledge
    # builds and the signing fledge build is given.
    def test_the_programs_command_line_reaches_the_project_and_fledge
      options = [
        "--identifier",
        "org.example.Sample",
        "--app-version",
        "1.2.3",
        "--sign",
        "Developer ID Application: Me (TEAM)",
        "--notarize",
        "sample-profile",
  ]
      fuse(GAME, program: options) do |output, status, record, _folder|
        assert_predicate status, :success?, output
        refute_nil record, output
        nodes = record.fetch("files")["fledge.kdl"].lines(chomp: true)

        assert_includes nodes, 'identifier "org.example.Sample"'
        assert_includes nodes, 'version "1.2.3"'
        signing = ["--sign", "Developer ID Application: Me (TEAM)", "--notarize", "sample-profile"]

        assert_equal signing, record.fetch("arguments")[3...-1]
      end
    end

    def test_a_game_that_names_nothing_is_named_for_its_archive
      fuse({ "main.rb" => "\n" }) do |output, _status, record, _folder|
        refute_nil record, output
        files = record.fetch("files")

        assert_equal [*FUSER.keys, "fledge.kdl", "game/Sample Game/main.rb", "main.rb", CACHED_GEM], files.keys, output
        nodes = files["fledge.kdl"].lines(chomp: true)

        assert_includes nodes, 'name "Sample Game"'
        assert_includes nodes, 'identifier "com.example.Sample-Game"'
      end
    end

    # Fledge runs Git for a project with a .gitignore, and the person may
    # have none. The app ships what the game's .gitignore ignores.
    def test_a_game_with_a_gitignore_needs_no_git
      fuse(GAME.merge(".gitignore" => "*.rb\n", "lib/.gitignore" => "*.rb\n")) do |output, _status, record, _folder|
        refute_nil record, output
        files = record.fetch("files").keys

        assert_empty files.grep(/gitignore/)
        assert_includes files, "game/SampleGame/lib/helper.rb"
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

    # Its app would hold none of the gems, and the person reads that here,
    # rather than its players in an error.
    def test_a_game_with_a_gemfile_makes_no_app_and_leads_to_the_guide
      fuse(GAME.merge("Gemfile" => "gem \"rainbow\"\n"), program: []) do |output, status, record, folder|
        assert_equal 1, status.exitstatus, output
        assert_nil record
        assert_includes output, "lota fuser: Sample Game.lota has a Gemfile. The fuser can't put gems in an app, only Lota and Ruby's " \
          "standard library.\nIf the game needs its gems, make the app another way: #{Fuser::GEMS_GUIDE}\n"
        assert_empty Dir.glob(File.join(folder, "out", "*"))
      end
    end

    # Fusing a LÖVE game runs none of its code, and a conf.lua that raises
    # shows its error when the game starts, before love.init names the save
    # folder from t.identity (boot.lua:244-247, 394-396, and 440-442). So a
    # conf.rb that raises, such as one that requires a gem the fuser does not
    # ship, makes the app all the same, named for its archive, which then
    # shows that error, and the fuser says so.
    def test_a_conf_that_raises_makes_the_app_named_for_its_archive_and_says_what_it_raised
      conf = "def Lota.conf(t)\n  t.identity = \"SampleGame\"\n  require \"no_such_gem\"\nend\n"
      fuse(GAME.merge("conf.rb" => conf)) do |output, status, record, _folder|
        assert_predicate status, :success?, output
        refute_nil record, output
        files = record.fetch("files")

        assert_equal conf, files["game/Sample Game/conf.rb"]
        nodes = files["fledge.kdl"].lines(chomp: true)

        assert_includes nodes, 'name "Sample Game"'
        assert_includes nodes, 'identifier "com.example.Sample-Game"'
        assert_includes output, "lota fuser: the game's conf.rb raised LoadError: cannot load such file -- no_such_gem. " \
          "The app shows that error when it starts, as a fused LÖVE game shows an error in its conf.lua.\n"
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
        refute_includes output, "raised"
      end
    end

    def test_a_failed_build_says_so_after_what_fledge_said
      fuse(GAME, environment: { "FUSER_FAIL" => "3" }) do |output, _status, _record, _folder|
        assert_includes output, "fledge build: what Fledge says"
        assert_operator output.index("fledge build: what Fledge says"), :<, output.index("Error: fledge build failed (exit status 3)")
      end
    end

    def test_the_program_says_what_a_conf_raised
      fuse(GAME.merge("conf.rb" => "raise \"not today\"\n"), program: []) do |output, status, record, _folder|
        assert_predicate status, :success?, output
        refute_nil record, output
        assert_includes output, "lota fuser: the game's conf.rb raised RuntimeError: not today. "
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
