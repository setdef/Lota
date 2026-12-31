# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
require_relative "fuser_fixture"
require_relative "replaced_method"
require "digest"
require "lota/fuser"
require "stringio"

module Lota
  # What the fuser makes of a game once it is out of its archive: the project
  # that Fledge builds, and what the person who dropped the game reads. The
  # engine's filesystem takes one archive in a process, so here a folder
  # stands in for what it unpacks, and test/native/fuser_run_test.rb unpacks
  # real ones, each in a Ruby of its own.
  class FuserBuildTest < Minitest::Test
    include CallbackHelper
    include ReplacedMethod

    GAME = FuserFixture::GAME

    # A Fuser whose archive has the files in the folder beside it.
    class Unpacked < Fuser
      private def unpack(folder)
        FileUtils.cp_r("#{@archive}.files", folder)
        folder
      end
    end

    def setup
      super
      @load_path = $LOAD_PATH.dup
      @folder = Dir.mktmpdir("lota-fuser-build-")
      @archive = File.join(@folder, "Sample Game.lota")
      @fuser = FuserFixture.new(@folder)
    end

    def teardown
      $LOAD_PATH.replace(@load_path)
      FileUtils.rm_rf(@folder)
      super
    end

    # Writes the archive that has the game of +files+.
    def drop(files)
      File.write(@archive, "an archive")
      files.each do |name, text|
        path = File.join("#{@archive}.files", name)
        FileUtils.mkdir_p((text == :directory) ? path : File.dirname(path))
        File.write(path, text) unless text == :directory
      end
    end

    # The status, standard output, and standard error of the fuser's program
    # given the game of +files+ and +arguments+.
    def main(files, *arguments, fledge: @fuser.fledge, gem_file: @fuser.gem_file, windows: false)
      drop(files)
      status = nil
      out, err = capture_subprocess_io do
        status = Unpacked.main(@fuser.entry, [@archive, *arguments], out: $stdout, err: $stderr, fledge:, gem_file:, windows:)
      end
      [status, out, err]
    end

    # The lines of the project's fledge.kdl.
    def nodes = @fuser.record.fetch("files").fetch("fledge.kdl").lines(chomp: true)

    # The files of the project of a game with the identity +folder+.
    def project_of(folder, *game)
      [*FuserFixture::FUSER.keys, "fledge.kdl", *game.map { |name| "game/#{folder}/#{name}" }, "main.rb", FuserFixture::CACHED_GEM]
    end

    def test_the_project_has_the_game_what_starts_it_and_the_gem_that_the_fuser_runs_on
      status, out, = main(GAME, @fuser.out)
      files = @fuser.record.fetch("files")

      assert_equal [0, "#{@fuser.out}/Sample Game-x86_64-linux.tar.gz\n"], [status, out]
      assert_equal project_of("SampleGame", "conf.rb", "lib/helper.rb", "main.rb"), files.keys
      assert_equal Fuse.entry_script("SampleGame"), files.fetch("main.rb")
      assert_equal FuserFixture::FUSER, files.slice(*FuserFixture::FUSER.keys)
      assert_equal "Lota's gem", files.fetch(FuserFixture::CACHED_GEM)
      assert_equal ['name "Sample Game: Deluxe"', 'identifier "com.example.SampleGame"'], nodes.grep(/\A(?:name|identifier) /)
    end

    def test_without_a_folder_the_app_goes_beside_the_game
      _, out, = main(GAME)

      assert_equal "#{@folder}/Sample Game-x86_64-linux.tar.gz\n", out
    end

    # Fledge would download a runtime, and keep it in the person's cache.
    def test_fledge_builds_with_the_fusers_downloads_as_its_cache
      _, _, err = main(GAME, @fuser.out)

      assert_equal ["build", "--out", @fuser.out], @fuser.record.fetch("arguments")[...-1]
      assert_equal({ "fledge/runtimes/v1.2.3/SHA256SUMS" => "sums\n" }, @fuser.record.fetch("cache"))
      assert_equal "fledge build: what Fledge says\n", err
    end

    def test_what_the_developer_leaves_out_is_left_to_fledge
      main(GAME)

      assert_empty nodes.grep(/\A(?:version|icon) /)
    end

    # The program's own command line, as CI runs it.
    def test_the_programs_command_line_reaches_the_project_and_fledge
      signing = ["--sign", "Developer ID Application: Me (TEAM)", "--notarize", "sample-profile"]
      main(GAME, "--identifier", "org.example.Sample", "--app-version", "1.2.3", *signing)

      assert_equal ['identifier "org.example.Sample"', 'version "1.2.3"'], nodes.grep(/\A(?:identifier|version) /).sort
      assert_equal signing, @fuser.record.fetch("arguments")[3...-1]
    end

    # A command has spaces and quotes, and Fledge takes one from the
    # environment too.
    def test_a_sign_command_reaches_fledge_as_one_argument_or_in_the_environment
      command = 'signtool sign /fd sha256 /tr "http://timestamp.example.com" %1'
      main(GAME, "--sign-command", command)

      assert_equal ["--sign-command", command], @fuser.record.fetch("arguments")[3...-1]

      ENV["FLEDGE_SIGN_COMMAND"] = "sign-it %1"
      main(GAME)

      assert_equal "sign-it %1", @fuser.record.fetch("environment").fetch("FLEDGE_SIGN_COMMAND")
      assert_empty @fuser.record.fetch("arguments")[3...-1]
    ensure
      ENV.delete("FLEDGE_SIGN_COMMAND")
    end

    def test_a_game_that_names_nothing_is_named_for_its_archive
      main({ "main.rb" => "\n" })

      assert_equal project_of("Sample Game", "main.rb"), @fuser.record.fetch("files").keys
      assert_equal ['name "Sample Game"', 'identifier "com.example.Sample-Game"'], nodes.grep(/\A(?:name|identifier) /)
    end

    # A file manager zips a folder that way, and macOS adds a folder of its
    # own beside it.
    def test_a_game_zipped_with_its_folder_is_refused_before_anything_is_written
      status, out, err = main({ "__MACOSX/star-catcher/main.rb" => "", "star-catcher/main.rb" => "\n" }, @fuser.out)

      assert_equal [1, "", nil], [status, out, @fuser.record]
      refute_path_exists @fuser.out
      assert_equal "lota fuser: Sample Game.lota has no main.rb at its top: main.rb is in its folder \"star-catcher\". " \
        "Compress what is in that folder, not the folder, and end the new file's name in .lota.\n", err
    end

    def test_a_game_with_no_main_rb_is_refused_even_with_a_conf_rb
      status, _, err = main({ "conf.rb" => "\n", "Main.rb" => "\n" })

      assert_equal [1, nil], [status, @fuser.record]
      assert_equal "lota fuser: Sample Game.lota has no main.rb at its top. In your game's folder, select main.rb and the " \
        "rest of the game, compress them, and end the new file's name in .lota.\n", err
    end

    # Gives the fuser a file of Ruby's that is +length+ characters in the app
    # that it makes of a game with no settings in the folder +out+.
    def give_the_runtime_a_file(out, length)
      folder = "#{out}/Sample Game-#{PLATFORM}/ruby/lib/"
      FileUtils.mkdir_p(File.join(File.dirname(@fuser.entry), "ruby", "lib"))
      File.write(File.join(File.dirname(@fuser.entry), "ruby", "lib", "x" * (length - folder.size)), "")
    end

    # makensis, which writes the setup program, opens no path of 260
    # characters.
    def test_on_windows_a_folder_too_deep_for_the_apps_files_is_refused_before_fledge_runs
      out = File.join(@folder, "out")
      give_the_runtime_a_file(out, 268)
      status, _, err = main({ "main.rb" => "\n" }, out, windows: true)

      assert_equal [1, nil], [status, @fuser.record]
      refute_path_exists out
      assert_equal "lota fuser: the path is too long for Windows. In #{out.tr('/', '\\')}, the app's longest file would be " \
        "at a path of 268 characters, and the setup program can't have one longer than 259. Move Sample Game.lota to a " \
        "folder with a path at least 9 characters shorter, such as C:\\Games, and make the app again. With --build, you can " \
        "name that folder after the .lota.\n", err
    end

    def test_on_windows_a_folder_one_character_too_deep_is_refused
      out = File.join(@folder, "out")
      give_the_runtime_a_file(out, 260)
      _, _, err = main({ "main.rb" => "\n" }, out, windows: true)

      assert_includes err, "a path at least 1 character shorter, such as"
    end

    def test_on_windows_a_folder_that_just_fits_the_apps_files_gets_the_app
      out = File.join(@folder, "out")
      give_the_runtime_a_file(out, 259)
      status, _, err = main({ "main.rb" => "\n" }, out, windows: true)

      assert_equal 0, status, err
    end

    def test_elsewhere_an_app_may_have_paths_of_any_length
      out = File.join(@folder, "out")
      give_the_runtime_a_file(out, 268)
      status, _, err = main({ "main.rb" => "\n" }, out)

      assert_equal 0, status, err
    end

    # Fledge gets the gems as it builds, so their paths are unknown until
    # then.
    def test_on_windows_a_failed_build_of_a_game_with_gems_says_what_to_do_about_a_path_too_long
      @fuser.fails_with(1)
      _, _, err = main(WITH_A_GEM, windows: true)

      assert_includes err, "When Fledge says that makensis failed opening a file, that file's path is too long for Windows: " \
        "make the app in a folder with a shorter path, such as C:\\Games."
    end

    # Fledge runs Git for a project with a .gitignore, and the person may
    # have none. The app ships what the game's .gitignore ignores.
    def test_a_game_with_a_gitignore_needs_no_git
      main(GAME.merge(".gitignore" => "*.rb\n", "lib/.gitignore" => "*.rb\n"))

      assert_equal project_of("SampleGame", "conf.rb", "lib/helper.rb", "main.rb"), @fuser.record.fetch("files").keys
    end

    PLATFORM = Fuse.platform_name(Fuse.this_platform)

    # A game that asks for a gem, with what Bundler left in its folder.
    WITH_A_GEM = GAME.merge(
      "Gemfile" => "gem \"rainbow\"\n",
      "Gemfile.lock" => "GEM\n  specs:\n    rainbow (3.0.0)\n\nPLATFORMS\n  #{PLATFORM}\n\nDEPENDENCIES\n  rainbow\n",
      "vendor/cache/rainbow-3.0.0.gem" => "rainbow",
      "vendor/bundle/x.rb" => "",
      ".bundle/config" => ""
    ).freeze

    # The fuser's Fledge locks the project, and builds it with the game's gems
    # and the fuser's Lota.
    def test_a_game_with_gems_is_locked_by_the_fusers_fledge_and_built_with_them
      status, _, err = main(WITH_A_GEM)
      files = @fuser.record.fetch("files")

      assert_equal 0, status, err
      assert err.start_with?("Sample Game.lota uses gems (rainbow). "), err
      assert_includes files.fetch("Gemfile"), %(eval_gemfile "game/SampleGame/Gemfile"\n\ngem "lota")
      assert_equal "locked by bundle lock --add-platform #{PLATFORM} --add-checksums\nCHECKSUMS\n  lota (1.2.3-x86_64-linux-gnu) " \
        "sha256=#{Digest::SHA256.hexdigest("Lota's gem")}\n", files.fetch("Gemfile.lock")
      assert_equal [".bundle/config", FuserFixture::CACHED_GEM, "vendor/cache/rainbow-3.0.0.gem"], files.keys.grep(/vendor|bundle/)
    end

    # Bundler keeps what it downloads in the person's home unless it is told
    # of another folder, and Git asks for a password.
    def test_what_gets_the_gems_leaves_nothing_behind_and_asks_nobody
      main(WITH_A_GEM)
      environment = @fuser.record.fetch("environment")

      assert_equal File.join(environment.fetch("XDG_CACHE_HOME"), "bundler"), environment.fetch("BUNDLE_USER_CACHE")
      assert environment.fetch("BUNDLE_GEMFILE").end_with?("/project/Gemfile")
      assert_equal "0", environment.fetch("GIT_TERMINAL_PROMPT")
    end

    def test_a_lock_that_fails_makes_no_app
      @fuser.lock_fails_with(17)
      status, _, err = main(WITH_A_GEM)

      assert_equal [1, nil], [status, @fuser.record]
      assert_includes err, "lota fuser: the game's gems (rainbow) come over the network, and Bundler couldn't reach a server"
    end

    # Fledge may say only that a gem didn't compile.
    def test_a_failed_build_of_a_game_with_gems_says_which_they_are_and_leads_to_the_guide
      @fuser.fails_with(1)
      _, _, err = main(WITH_A_GEM)

      assert_includes err, "Fledge says above why.\nThe game uses gems (rainbow). When one of them didn't compile, this computer needs a C " \
        "compiler: https://github.com/setdef/Lota/blob/trunk/doc/guide/sharing.md#a-game-with-gems\n"
      assert_match(/^#+ A game with gems$/, File.read(File.expand_path("../doc/guide/sharing.md", __dir__)))
    end

    def test_a_game_that_lacks_what_its_gems_need_makes_no_app
      status, _, err = main(WITH_A_GEM.except("Gemfile.lock"))

      assert_equal [1, nil], [status, @fuser.record]
      assert_includes err, "lota fuser: Sample Game.lota has a Gemfile and no Gemfile.lock"
    end

    # The app would start, under the archive's name in place of its own.
    def test_a_conf_that_requires_one_of_the_games_gems_makes_no_app
      status, _, err = main(WITH_A_GEM.merge("conf.rb" => "def Lota.conf(t)\n  require \"no_such_gem\"\nend\n"))

      assert_equal [1, nil], [status, @fuser.record]
      assert_includes err, "lota fuser: Sample Game.lota's conf.rb raised LoadError: cannot load such file -- no_such_gem\n"
    end

    # Its app is every other's: the fuser's Gemfile, and nothing locked.
    def test_a_game_whose_gemfile_lists_only_tools_is_made_into_an_app_as_any_other
      status, _, err = main(GAME.merge("Gemfile" => "gem \"minitest\", group: :test\n", ".bundle/config" => ""))
      files = @fuser.record.fetch("files")

      assert_equal [0, "fledge build: what Fledge says\n"], [status, err]
      assert_equal project_of("SampleGame", "Gemfile", "conf.rb", "lib/helper.rb", "main.rb"), files.keys
      assert_equal FuserFixture::FUSER, files.slice(*FuserFixture::FUSER.keys)
    end

    # Fusing a LÖVE game runs none of its code, and a conf.lua that raises
    # shows its error when the game starts, before love.init names the save
    # folder from t.identity (boot.lua:244-247, 394-396, and 440-442). So a
    # conf.rb that raises, such as one that requires a gem the fuser does not
    # ship, makes the app all the same, named for its archive, which then
    # shows that error, and the fuser says so.
    def test_a_conf_that_raises_makes_the_app_named_for_its_archive_and_says_what_it_raised
      conf = "def Lota.conf(t)\n  t.identity = \"SampleGame\"\n  require \"no_such_gem\"\nend\n"
      status, _, err = main(GAME.merge("conf.rb" => conf))

      assert_equal 0, status
      assert_equal conf, @fuser.record.fetch("files").fetch("game/Sample Game/conf.rb")
      assert_equal ['name "Sample Game"', 'identifier "com.example.Sample-Game"'], nodes.grep(/\A(?:name|identifier) /)
      assert_includes err, "\nlota fuser: the game's conf.rb raised LoadError: cannot load such file -- no_such_gem. " \
        "The app shows that error when it starts, as a fused LÖVE game shows an error in its conf.lua.\n"
    end

    def test_a_failed_build_says_so_after_what_fledge_said
      @fuser.fails_with(3)
      status, out, err = main(GAME)

      assert_equal [1, ""], [status, out]
      assert_equal "fledge build: what Fledge says\n" \
        "lota fuser: fledge build failed (exit status 3). Fledge says above why.\n", err
    end

    def test_the_fuser_runs_its_own_fledge_unless_given_another
      error = assert_raises(Errno::ENOENT) { main(GAME, fledge: nil) }

      assert_includes error.message, Fuser.fledge_program(@fuser.entry)
    end

    def test_the_app_ships_the_gem_that_the_fuser_keeps_unless_given_another
      kept = @fuser.gem_file
      replacing(Fuse, :installed_gem, -> (platform) { kept if platform == Fuse.this_platform }) { main(GAME, gem_file: nil) }

      assert_equal "Lota's gem", @fuser.record.fetch("files").fetch(FuserFixture::CACHED_GEM)
    end

    # What the engine's filesystem was told as the fuser opened the archive,
    # +open+ or not before, and what the fuser made of it: the folder that
    # the archive was unpacked into, or the message of the Fuser::Error. The
    # filesystem names +source+ as what it mounted.
    def unpack(open:, source: @archive, archive: -> (folder) { folder })
      told = []
      answers = {
        open?: -> { open },
        open: -> { told << :open },
        init: -> (_) { told << :init },
        set_source: -> (path) { (told << path) && source.empty? && raise("Could not set source.") },
      }
      folder = with_engine(answers.to_a) do
        replacing(Filesystem, :source, -> { source }) do
          replacing(Archive, :new, -> (_) { Struct.new(:unpacks) { def unpack(folder) = unpacks.call(folder) }.new(archive) }) do
            Fuser.new(@archive, entry: @fuser.entry, out: @fuser.out).__send__(:unpack, "unpacked")
          end
        end
      end
      [told, folder]
    rescue Fuser::Error => e
      [told, e.message]
    end

    def with_engine(answers, &block)
      (name, answer), *rest = answers
      name ? replacing(Native::Filesystem, name, answer) { with_engine(rest, &block) } : block.call
    end

    # LÖVE's filesystem opens once in a process.
    def test_the_archive_is_unpacked_through_the_engines_filesystem_opened_once
      assert_equal [[:open, :init, @archive], "unpacked"], unpack(open: false)
      assert_equal [[@archive], "unpacked"], unpack(open: true)
    end

    def test_an_archive_that_the_engine_cannot_read_or_lota_refuses_is_said_to_be
      _, unreadable = unpack(open: true, source: "")
      _, refused = unpack(open: true, archive: -> (_) { raise Archive::Refused, "its entry is native code" })

      assert_equal "#{@archive} is not a game in one file: it cannot be read as a zip.", unreadable
      assert_equal "its entry is native code", refused
    end
  end
end
