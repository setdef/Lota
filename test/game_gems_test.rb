# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "bundler"
require "digest"
require "lota/fuse"
require "lota/fuse/git"
require "lota/fuse/groups"
require "open3"
require "rubygems/package"
require "tmpdir"

module Lota
  # What the project of a game's app takes of the game's gems: its Gemfile,
  # its lockfile, what its vendor/cache holds, and the groups that Bundler's
  # settings choose (doc/contributors/design/packaging.md, "A game with
  # gems"). One test locks a project with the real Bundler.
  class GameGemsTest < Minitest::Test
    PLATFORM = "arm64-darwin"

    # Bundler's settings of whoever runs the tests stay out of them.
    SETTINGS = %w[BUNDLE_WITH BUNDLE_WITHOUT BUNDLE_APP_CONFIG BUNDLE_CONFIG BUNDLE_USER_CONFIG BUNDLE_USER_HOME].freeze

    def setup
      super
      @root = Dir.mktmpdir("lota-game-gems")
      @game = File.join(@root, "game")
      @project = File.join(@root, "project")
      FileUtils.mkdir_p([@game, @project])
      @settings = SETTINGS.to_h { |name| [name, ENV.delete(name)] }
      ENV["BUNDLE_USER_CONFIG"] = File.join(@root, "home", ".bundle", "config")
    end

    def teardown
      ENV.update(@settings)
      FileUtils.remove_entry(@root)
      super
    end

    def write(name, text, folder: @game)
      path = File.join(folder, name)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
    end

    def read(name)
      File.read(File.join(@project, name))
    end

    # A Gemfile.lock as Bundler writes one, for a game that asks for Lota,
    # rainbow (pure Ruby), and fast_blank (a C extension), with Lota from
    # the game's vendor/cache for two platforms.
    LOCKFILE = <<~LOCK
      GEM
        remote: https://rubygems.org/
        specs:
          fast_blank (1.0.1)
          lota (#{Lota::VERSION}-arm64-darwin)
          lota (#{Lota::VERSION}-x86_64-linux-gnu)
          rainbow (3.0.0)

      PLATFORMS
        arm64-darwin
        x86_64-linux-gnu

      DEPENDENCIES
        fast_blank
        lota (= #{Lota::VERSION})
        rainbow (~> 3.0)

      CHECKSUMS
        fast_blank (1.0.1) sha256=269fc30414fed4e6403bc4a49081e1ea539f8b9226e59276ed1efaefabaa17ea
        lota (#{Lota::VERSION}-arm64-darwin)
        lota (#{Lota::VERSION}-x86_64-linux-gnu)
        rainbow (3.0.0) sha256=0000000000000000000000000000000000000000000000000000000000000000

      BUNDLED WITH
        4.0.20
    LOCK

    # The gems of a game that has the lockfile +lockfile+.
    def gems(lockfile = LOCKFILE, platform: PLATFORM)
      write("Gemfile.lock", lockfile)
      Fuse::GameGems.new(@game, platform)
    end

    def test_the_project_asks_for_lota_once_whether_the_game_asks_for_it_or_not
      without = LOCKFILE.gsub(/^ +lota .*\n/, "")

      assert_equal %(eval_gemfile "game/Sample/Gemfile"\n), gems.gemfile("game/Sample")
      assert_equal %(eval_gemfile "game/Sample/Gemfile"\n\ngem "lota", "#{Lota::VERSION}"\n), gems(without).gemfile("game/Sample")
    end

    def test_the_project_is_locked_for_the_apps_platform_alone
      assert_equal [%w[lock --remove-platform x86_64-linux-gnu], ["lock", "--add-platform", PLATFORM, "--add-checksums"]], gems.lock_commands
      assert_equal [["lock", "--add-platform", PLATFORM, "--add-checksums"]], gems(LOCKFILE.sub("  x86_64-linux-gnu\n\n", "\n")).lock_commands
    end

    # A gem that no server has is in the game's vendor/cache, and one from
    # Git is a folder there.
    def test_the_project_gets_what_the_games_cache_holds_for_this_platform_but_for_lota
      write("vendor/cache/lota-#{Lota::VERSION}-arm64-darwin.gem", "the gem developers install")
      write("vendor/cache/lota-#{Lota::VERSION}-x86_64-linux-gnu.gem", "Lota for another platform")
      write("vendor/cache/chunky-1.0.0-x86_64-linux-gnu.gem", "another platform's")
      write("vendor/cache/my_gem-1.0.0.gem", "a gem only vendor/cache holds")
      write("vendor/cache/my_git_gem-abc123/my_git_gem.gemspec", "a git gem bundle cache --all keeps")
      gems(LOCKFILE.sub("    fast_blank", "    chunky (1.0.0-x86_64-linux-gnu)\n    fast_blank")).write(@project)

      assert_equal ["my_gem-1.0.0.gem", "my_git_gem-abc123"], Dir.children(File.join(@project, "vendor/cache")).sort
      assert_equal "a git gem bundle cache --all keeps", read("vendor/cache/my_git_gem-abc123/my_git_gem.gemspec")
    end

    # The gem lota that developers install holds the whole app, and has the
    # name of the gem inside it that goes into a player's app.
    def test_the_checksum_of_the_gem_developers_install_never_reaches_bundler_or_the_app
      checksum = "lota (#{Lota::VERSION}-arm64-darwin) sha256="
      locked = LOCKFILE.sub("lota (#{Lota::VERSION}-arm64-darwin)\n  lota", "#{checksum}#{'ab' * 32}\n  lota")
      gems(locked).write(@project)
      library = File.join(@root, "lota-#{Lota::VERSION}-arm64-darwin.gem")
      File.write(library, "the library")

      assert_includes locked, checksum
      assert_equal LOCKFILE, read("Gemfile.lock")

      Fuse::GameGems.pin(@project, library)

      assert_equal ["#{checksum}#{Digest::SHA256.hexdigest('the library')}"], read("Gemfile.lock").scan(/lota .*sha256.*/)
    end

    def test_a_lockfile_is_read_as_bundler_writes_it
      locked = Fuse::Lockfile.parse(LOCKFILE.sub("  fast_blank\n", "  fast_blank!\n"))

      assert_equal %w[arm64-darwin x86_64-linux-gnu], locked.platforms
      assert_equal %w[fast_blank lota rainbow], locked.dependencies
      assert_equal [Lota::VERSION], locked.versions("lota")
      assert_equal ["3.0.0"], locked.versions("rainbow")
      assert_empty locked.versions("fledge")
      assert locked.depends_on?("lota")
      refute locked.depends_on?("fledge")
      assert locked.covers?("arm64-darwin")
      refute locked.covers?("aarch64-linux-gnu")
      assert_equal ["x86_64-linux-gnu"], locked.other_platforms("arm64-darwin")
      assert_equal ["lota-#{Lota::VERSION}-x86_64-linux-gnu.gem"], locked.other_builds("arm64-darwin")
      assert_equal ["lota-#{Lota::VERSION}-arm64-darwin.gem"], locked.other_builds("x86_64-linux-gnu")
    end

    def test_a_checksum_goes_to_the_build_it_is_for_in_the_checksums_alone
      text = "DEPENDENCIES\n  lota (= 1.0.0)\n\nCHECKSUMS\n  lota (1.0.0)\n  lota (1.0.0-arm64-darwin) sha256=12\n  rake (13.0.0) sha256=ab\n\n" \
        "BUNDLED WITH\n  4.0.22\n"

      assert_equal text.sub("sha256=12", "sha256=34"), Fuse::Lockfile.with_checksum(text, "lota", "1.0.0-arm64-darwin", "34")
      assert_equal text.sub(" sha256=12", ""), Fuse::Lockfile.without_checksums(text, "lota")
      assert_equal text, Fuse::Lockfile.with_checksum(text, "lota", "1.0.1", "34")
    end

    def test_a_lockfile_covers_a_platform_by_any_name_rubygems_matches_and_by_ruby
      versioned = Fuse::Lockfile.parse("PLATFORMS\n  arm64-darwin-24\n  x86_64-linux\n  java\n")

      assert versioned.covers?("arm64-darwin")
      assert versioned.covers?("x86_64-linux-gnu")
      refute versioned.covers?("x64-mingw-ucrt")
      assert_equal %w[x86_64-linux java], versioned.other_platforms("arm64-darwin")
      assert Fuse::Lockfile.parse("PLATFORMS\n  ruby\n").covers?("x64-mingw-ucrt")
      assert_empty Fuse::Lockfile.parse("PLATFORMS\n  ruby\n  x64-mingw-ucrt").other_platforms("x64-mingw-ucrt")
    end

    # The developer says which groups ship as Bundler takes it, for the
    # game's folder: its own .bundle/config, then the environment, then
    # the developer's own settings. A group in with ships, whatever without
    # says.
    def test_bundlers_with_and_without_for_the_game_choose_the_groups_the_app_ships
      assert_equal %(---\nBUNDLE_WITHOUT: ""\nBUNDLE_WITH: ""\n), Fuse::Groups.of(@game).config

      write(".bundle/config", %(---\nBUNDLE_WITH: "test"\n))
      write(".bundle/config", %(---\nBUNDLE_WITH: "development"\nBUNDLE_WITHOUT: "docs"\n), folder: File.join(@root, "home"))
      ENV["BUNDLE_WITHOUT"] = "server:test"

      assert_equal %(---\nBUNDLE_WITHOUT: "server"\nBUNDLE_WITH: "test"\n), Fuse::Groups.of(@game).config
    end

    # Writes a gem at +path+, with +extconf+ for its extension if there is one.
    def build_gem(path, name, version, platform: "ruby", extconf: nil)
      Dir.mktmpdir("lota-game-gem") do |dir|
        spec = Gem::Specification.new(name, version) do |gem|
          gem.platform = platform
          gem.summary = "A gem of Lota's tests"
          gem.authors = ["Lota's tests"]
          gem.extensions = gem.files = ["ext/extconf.rb"] if extconf
        end
        write("ext/extconf.rb", extconf, folder: dir) if extconf
        FileUtils.mkdir_p(File.dirname(path))
        Dir.chdir(dir) { Gem::Package.build(spec, true, false, path) }
      end
    end

    # Runs this Ruby's Bundler with +words+ in +folder+, outside the bundle
    # these tests run in.
    def bundle(folder, *words)
      environment = Fuse.environment(folder).merge("RUBYOPT" => nil)
      output, status = Open3.capture2e(environment, RbConfig.ruby, Gem.bin_path("bundler", "bundle"), *words, chdir: folder)

      assert status.success?, output
    end

    # The app ships the default group of a game's Gemfile alone, so
    # compiling its other groups gives the player nothing. Here the real
    # Bundler locks the game, as its developer would, and the project, with
    # no gem server to reach, and a development gem whose extension can only
    # fail: nothing compiles it.
    def test_a_development_gem_with_an_extension_is_locked_and_never_compiled
      platform = Fuse.platform_name(Fuse.this_platform)
      skip "Lota has no gem for #{Fuse.this_platform}" unless platform
      marker = File.join(@root, "compiled")
      lota = "lota-#{Lota::VERSION}-#{platform}.gem"
      build_gem(File.join(@game, "vendor/cache", lota), "lota", Lota::VERSION, platform:)
      build_gem(File.join(@game, "vendor/cache/broken-1.0.0.gem"), "broken", "1.0.0", extconf: "File.write(#{marker.dump}, '')\nabort\n")
      write("Gemfile", %(gem "lota", "#{Lota::VERSION}"\n\ngroup :development do\n  gem "broken"\nend\n))
      bundle(@game, "lock")
      gems = Fuse::GameGems.new(@game, platform)
      gems.write(@project)
      FileUtils.cp(File.join(@game, "vendor/cache", lota), File.join(@project, "vendor/cache"))
      FileUtils.cp_r(@game, File.join(@project, "game"))
      File.write(File.join(@project, "Gemfile"), gems.gemfile("game"))
      gems.lock_commands.each { |words| bundle(@project, *words) }

      assert_includes read("Gemfile.lock"), "\n    broken (1.0.0)\n"
      refute_path_exists marker
    end

    # Writes empty programs that stand in for Git, git.CMD where Windows
    # looks for a program by its extension, and has PATH hold them alone.
    def with_gits
      names = %w[git git.CMD].map { |name| File.join(@root, name) }
      names.each { |path| File.write(path, "") && File.chmod(0o755, path) }
      path = ENV.fetch("PATH")
      ENV["PATH"] = @root
      yield names
    ensure
      ENV["PATH"] = path
    end

    # On a Mac without Apple's command line tools, /usr/bin/git only offers
    # to install them.
    def test_a_macs_git_counts_only_when_apples_tools_are_there
      [[true, true], [false, false], [nil, false]].each do |tools, expected|
        git = Fuse::Git.new(PLATFORM)
        git.define_singleton_method(:program) { "/usr/bin/git" }
        git.define_singleton_method(:system) { |*_command, **_options| tools }

        assert_equal expected, git.there?
      end
    end

    # Windows finds a program by the extensions PATHEXT names. Elsewhere it is
    # found by its name alone, where the computer takes that file for a
    # program. Windows never takes a file with no extension for one.
    def test_git_is_found_on_the_path_and_on_windows_by_its_extension
      git = Fuse::Git.new("x64-mingw-ucrt")
      with_gits do |unix, windows|
        assert_equal windows, git.__send__(:program, windows: true)
        assert_equal [[unix].find { |file| File.executable?(file) }], [git.__send__(:program, windows: false)]
        assert_predicate git, :there?
        [unix, windows].each { |path| File.delete(path) }

        refute_predicate git, :there?
      end
    end
  end
end
