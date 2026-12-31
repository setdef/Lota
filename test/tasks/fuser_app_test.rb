# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/fuser_app"
require_relative "../../tasks/release"
require "open3"
require "rbconfig"
require "tmpdir"

# What the fuser app's project has beyond every app's: the fledge.kdl nodes
# Fledge's guide asks of an app that builds apps, and an entry script that
# makes an app when its program is given --build and starts the window
# otherwise. Building it with the real Fledge, and making an app with it,
# is the fuser's run on a build of its own.
class FuserAppTest < Minitest::Test
  ROOT = File.expand_path("../..", __dir__)

  def setup
    super
    @out = Dir.mktmpdir("lota-fuser-app-test")
  end

  def teardown
    FileUtils.remove_entry(@out)
    super
  end

  def fuser_app
    FuserApp.new(File.join(@out, "lota.gem"), @out)
  end

  def test_the_fuser_carries_fledge_and_its_downloads_and_is_offered_for_a_lota
    nodes = fuser_app.__send__(:fledge_nodes, FuserApp::NAME, FuserApp::IDENTITY).map(&:to_s)

    assert_includes nodes, 'name "Lota Fuser"'
    assert_equal Release::APPS.fetch("fuser"), FuserApp::NAME, "a release publishes the fuser by its name"
    assert_includes nodes, 'identifier "com.setdef.lota.Fuser"'
    assert_includes nodes, %(version "#{Lota::VERSION}"), "the fuser carries the version of the Lota it ships"
    assert_includes nodes, "build-tools #true"
    assert_includes nodes, 'ship-ignored "game/LotaFuser" "NOTICES.txt" "downloads"'
    assert_includes nodes, %(file-association "Lota game" {\n    extensions "lota"\n})
  end

  def test_the_entry_script_given_build_makes_an_app_before_it_starts_the_window
    script = fuser_app.__send__(:entry_script, FuserApp::IDENTITY)

    assert_operator script.index("Fuser.main"), :<, script.index("Lota::Boot.new")
    Dir.mktmpdir do |folder|
      File.write(File.join(folder, "main.rb"), script)
      output, status = Open3.capture2e(RbConfig.ruby, "-I#{File.join(ROOT, 'lib')}", File.join(folder, "main.rb"), "--build")

      assert_equal 1, status.exitstatus, output
      assert_includes output, "lota fuser: --build needs the game in one file to make an app of"
    end
  end

  # Fuse gives the project a Gemfile that asks for Lota alone, which every
  # app the fuser makes gets too.
  def test_the_fuser_is_a_game_of_its_window_with_no_gems_of_its_own
    app = fuser_app
    game = app.instance_variable_get(:@directory)

    assert_equal File.join(@out, "fuser-game"), game
    assert_equal FuserApp::GAME, Dir.children(game).to_h { |name| [name, File.read(File.join(game, name))] }
  end

  # Fledge, which here leaves in the cache it is given what the real one
  # leaves there, or fails.
  def downloads(script)
    Dir.mktmpdir do |folder|
      fledge = File.join(folder, "bundle.rb")
      File.write(fledge, script)
      app = fuser_app
      into = File.join(folder, "downloads")
      app.__send__(:collect_downloads, [RbConfig.ruby, fledge], into, {})
      Dir.glob("**/*", base: into).select { |path| File.file?(File.join(into, path)) }.sort
    end
  end

  def test_the_downloads_are_the_files_fledge_downloads_and_not_what_it_made_of_them
    files = downloads(<<~RUBY)
      require "fileutils"
      %w[v1/SHA256SUMS kit.tar.gz kit.tar.gz.lock outfit/ab/ruby.tar.gz 62ad/fledge-runtime.tar.gz].each do |path|
        file = File.join(ENV.fetch("XDG_CACHE_HOME"), "fledge/runtimes", path)
        FileUtils.mkdir_p(File.dirname(file))
        File.write(file, "")
      end
    RUBY

    assert_equal %w[kit.tar.gz outfit/ab/ruby.tar.gz v1/SHA256SUMS], files
  end

  # The project is built once it has the downloads, which the fake fledge
  # says it finds in the folder it builds in.
  def test_the_fuser_is_built_with_the_downloads_in_its_project
    Dir.mktmpdir do |folder|
      fledge = File.join(folder, "bundle.rb")
      File.write(fledge, <<~RUBY)
        require "fileutils"
        FileUtils.mkdir_p(File.join(ENV.fetch("XDG_CACHE_HOME"), "fledge/runtimes/v1")) if ARGV.last.end_with?("main.rb")
        puts Dir.children("downloads") unless ARGV.last.end_with?("main.rb")
      RUBY
      app = fuser_app
      project = File.join(folder, "project")
      FileUtils.mkdir_p(project)
      paths = nil
      capture_io { paths = app.__send__(:build, [RbConfig.ruby, fledge], project, {}) }

      assert_equal ["v1"], paths
    end
  end

  def test_downloads_that_fail_stop_the_fusers_build
    error = assert_raises(FuserApp::Error) { downloads("exit 1") }

    assert_equal "Fledge says above why it could not build an empty program.", error.message
  end

  def test_the_window_makes_an_app_of_what_is_dropped_on_it_and_of_what_its_program_is_given
    main = FuserApp::GAME.fetch("main.rb")

    assert_includes main, "SCREEN.drop(file.filename)"
    assert_includes main, "arguments.each { |path| SCREEN.drop(path) }"
    assert_includes FuserApp::GAME.fetch("conf.rb"), "t.identity = \"LotaFuser\""
    assert_includes FuserApp::GAME.fetch("conf.rb"), "t.modules.audio = false"
  end
end
