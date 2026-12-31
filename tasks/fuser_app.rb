# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "rbconfig"
require "tmpdir"
require "lota"
require "lota/fuse"
require "lota/fuser"

module Lota
  # Builds the fuser app, which makes a game in one file dropped on it into an
  # app of its own (Lota::Fuser; doc/contributors/design/packaging.md, "A
  # game in one file"), as lota fuse builds a game: the fuser is a Lota game,
  # its window Lota::Fuser::Screen, whose Gemfile asks for Lota alone. An app
  # the fuser makes gets that Gemfile and its lockfile as they are.
  #
  # Its fledge.kdl adds what lota fuse never writes: build-tools, with which
  # Fledge puts itself in the fuser, as Fledge's guide asks of an app that
  # builds apps (docs/how-to/build-from-an-app.md, at Lota::Fuse::FLEDGE_REF);
  # and a file association for .lota, so macOS hands the app a game dropped on
  # its icon, as an event its window receives. The fuser also carries the
  # files Fledge downloads for a build on this platform, in
  # Lota::Fuser::DOWNLOADS, so that it needs no network (the guide's "Build
  # with no network"). Its entry script makes an app when its program is given
  # Lota::Fuser::BUILD, before anything opens a window, and otherwise starts
  # the window.
  #
  # The app's name, identity, identifier, and file type's name are NAME,
  # IDENTITY, IDENTIFIER, and FILE_TYPE. The fuser needs no sound, so its
  # conf.rb turns the audio and sound modules off.
  class ::FuserApp < Fuse
    # The app's name.
    NAME = "Lota Fuser"

    # The app's identity, under which it saves, and the folder of its game.
    IDENTITY = "LotaFuser"

    # The reverse-DNS name the systems know the app by, in the form Fledge
    # gives its own apps (com.setdef.fledge.NAME).
    IDENTIFIER = "com.setdef.lota.Fuser"

    # The name the systems give a .lota in the fuser's "Open With".
    FILE_TYPE = "Lota game"

    # The fuser's game: its window's settings, and the window, which is
    # Lota::Fuser::Screen.
    GAME = {
      "conf.rb" => <<~RUBY,
        # frozen_string_literal: true

        # Written by FuserApp (tasks/fuser_app.rb). The window's words are
        # printed as they change, each line at once.
        $stdout.sync = true

        def Lota.conf(t)
          t.identity = #{IDENTITY.dump}
          t.window.title = #{NAME.dump}
          t.window.width = 640
          t.window.height = 360
          t.modules.audio = false
          t.modules.sound = false
        end
      RUBY
      "main.rb" => <<~RUBY,
        # frozen_string_literal: true

        # Written by FuserApp (tasks/fuser_app.rb). The fuser's window, which
        # makes each game in one file dropped on it, or given to its program,
        # into an app.
        require "lota/fuser/screen"

        module Lota
          SCREEN = Fuser::Screen.new(File.expand_path("../..", __dir__))

          def self.load(arguments)
            arguments.each { |path| SCREEN.drop(path) }
          end

          def self.filedropped(file)
            SCREEN.drop(file.filename)
          end

          # What the window shows is printed too, each time it changes, for a
          # fuser started from a terminal.
          def self.update(_dt)
            shown = SCREEN.text
            SCREEN.update
            puts SCREEN.text unless SCREEN.text == shown
          end

          # What a person has to read comes last, so when the words don't
          # fit, the window shows the end of them.
          def self.draw
            width = Graphics.width - 48
            _, lines = Graphics.font.wrap(SCREEN.text, width)
            hidden = [(lines.size * Graphics.font.height) + 48 - Graphics.height, 0].max
            Graphics.printf(SCREEN.text, 24, 24 - hidden, width)
          end
        end
      RUBY
    }.freeze

    # Prepares to build the fuser into the folder +out+, shipping the Lota
    # gem at +gem_file+, and writes its game, with a Gemfile and its
    # lockfile, into +out+'s GAME_SOURCE folder.
    def initialize(gem_file, out)
      game = File.join(File.expand_path(out), "fuser-game")
      super(game, FuserApp.options(out), gem_file:)
      write_game(game, gem_file)
    end

    # The options lota fuse builds the fuser with, into the folder +out+: the
    # fuser's identifier, and the version of the Lota it ships as its own.
    def self.options(out)
      Fuse.options(out:, identifier: IDENTIFIER, app_version: Lota::VERSION)
    end

    # The nodes of fledge.kdl: lota fuse's, with build-tools, the downloads
    # though git may ignore them, and the file association for a .lota.
    private def fledge_nodes(name, identity, folder)
      [
        *super.map { |node| (node.name == "ship-ignored") ? node.with(values: [*node.values, Fuser::DOWNLOADS]) : node },
        Node.build("build-tools", true),
        Node.build("file-association", FILE_TYPE, children: [Node.build("extensions", "lota")]),
      ]
    end

    # The entry script: Lota::Fuser.main for a program given
    # Lota::Fuser::BUILD, and otherwise the fuser's window, as lota fuse
    # starts a game.
    private def entry_script(folder)
      script = super
      build = <<~RUBY
        if ARGV.first == #{Fuser::BUILD.dump}
          require "lota/fuser"

          module Lota
            exit Fuser.main(__dir__, ARGV.drop(1))
          end
        end
      RUBY
      script.sub(/^exit Lota::Boot/) { "#{build}#{$&}" }
    end

    # Writes the fuser's game into +game+, with a Gemfile that ships Lota,
    # from the gem at +gem_file+ in its vendor/cache, and locks it, as a
    # game's developer would.
    private def write_game(game, gem_file)
      FileUtils.rm_rf(game)
      cache = File.join(game, "vendor", "cache")
      FileUtils.mkdir_p(cache)
      GAME.each { |file, text| File.write(File.join(game, file), text) }
      FileUtils.cp(gem_file, cache)
      File.write(File.join(game, "Gemfile"), gemfile(IDENTITY, nil))
      unless system(environment(game), RbConfig.ruby, Gem.bin_path("bundler", "bundle"), "lock", chdir: game)
        raise Error, "Bundler could not lock the fuser's gems in #{game}."
      end
    end

    # The Gemfile of the fuser's game and of its project, the same file: it
    # asks for Lota itself, rather than evaluating the game's Gemfile in its
    # folder as lota fuse's project does, because every app the fuser makes
    # gets this Gemfile, and has another game in the place of that folder.
    private def gemfile(_folder, _locked)
      <<~RUBY
        # frozen_string_literal: true

        # Written by FuserApp (tasks/fuser_app.rb).
        source "https://rubygems.org"

        gem "lota", #{Lota::VERSION.dump}
      RUBY
    end

    # Builds the fuser as lota fuse builds a game, once its project has
    # what Fledge downloads for a build.
    private def build(bundle, folder, settings, why: nil)
      collect_downloads(bundle, File.join(folder, Fuser::DOWNLOADS), settings)
      super
    end

    # Copies into the folder +downloads+ the files Fledge downloads for a
    # build on this platform, which it leaves in its cache when it builds an
    # empty program: its release's SHA256SUMS, the kit, and Outfit's ruby. The
    # cache then also holds the runtime Fledge put together from the two,
    # which it makes again from them.
    private def collect_downloads(bundle, downloads, settings)
      Dir.mktmpdir("lota-fuser-downloads-") do |work|
        File.write(File.join(work, "main.rb"), "")
        cache = File.join(work, "cache")
        environment = environment(tools).merge(settings, "XDG_CACHE_HOME" => cache)
        command = [*bundle, "exec", "fledge", "build", "--out", File.join(work, "dist"), File.join(work, "main.rb")]
        raise Error, "Fledge says above why it could not build an empty program." unless system(environment, *command, out: File::NULL)

        FileUtils.mkdir_p(downloads)
        FileUtils.cp_r(Dir.glob(File.join(cache, "fledge/runtimes/{v*,outfit,*.tar.gz}")), downloads)
      end
    end
  end
end
