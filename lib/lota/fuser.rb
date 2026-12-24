# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "rbconfig"
require "tmpdir"
require_relative "archive"
require_relative "fuse"
require_relative "fuser/command_line"
require_relative "notices"

module Lota
  # Makes a game in one file, a <tt>.lota</tt>, into an app of its own,
  # inside the fuser app, an app Fledge built that ships Lota and Fledge
  # (doc/contributors/design/packaging.md, "A game in one file").
  #
  # The person who drops a game on the fuser has no Ruby, no Bundler, no
  # Git, no compiler, and maybe no network. The fuser already holds a
  # Ruby and the gems a game may use, each built for its system, so Fledge's
  # <tt>fledge build --from</tt> makes the new app by copying the fuser:
  # it keeps the fuser's runtime, gems, Gemfile, and lockfile, puts the
  # new project in place of the fuser's, gives the copy the project's
  # name and identity, and on macOS seals it again (Fledge's
  # doc/contributors/design/desktop-apps.md, "Building from a built app",
  # at the tag Fuse::FLEDGE_REF names). The new app is as large as the
  # fuser, holds only the fuser's gems, and runs only on the system it was
  # made on.
  #
  # Fuser turns the archive into that project, as Fledge leaves it to the
  # app it builds from: it unpacks the archive with Lota::Archive, through
  # the engine's filesystem, as the +lota+ program unpacks one, and refuses
  # what Lota::Archive refuses; reads the game's conf.rb without opening a
  # window (Lota::Boot#read_settings), or, when it raises, leaves the
  # settings LÖVE's defaults, as LÖVE starts a game whose conf.lua raised
  # with the name and identity it gave the game before (boot.lua:394-396
  # and 440-442), so the app is made, as fusing a LÖVE game runs none of
  # its code, and shows the error when it starts; and writes the project as
  # <tt>lota fuse</tt> writes one for a game without a Gemfile: the game
  # in a folder named for its identity (Fuse.folder_name), so it saves
  # where LÖVE's fused game saves (doc/contributors/design/game.md),
  # <tt>fledge.kdl</tt> with the app's name (Fuse.app_name) and a
  # placeholder identifier (Fuse.placeholder_identifier), the entry
  # script (Fuse.entry_script), and the app's notices, which are the
  # fuser's own, since the new app ships the very Lota gem the fuser ships,
  # at the same paths. Then it runs the +fledge+ command of the fuser's own
  # Fledge, as Fledge asks a framework to run it, with
  # <tt>RUBYOPT=-rbundler/setup</tt> and no +RUBYLIB+. The app comes as an
  # archive, on macOS as a disk image too, and on Linux, when asked, as a
  # <tt>.deb</tt>. A Windows setup program needs NSIS among the tools of
  # the app built from, and an AppImage its runtime, which only an app on
  # Fledge's opt-in runtime holds, whose licenses ask more of a game's
  # developer than notices do, and only the developer can accept those.
  #
  # The engine's filesystem takes one source in a process, and conf.rb
  # defines <tt>Lota.conf</tt>, so each archive is made into an app in a
  # process of its own: the fuser's own program, given BUILD, the archive,
  # and the folder to write to (Fuser.main), which the fuser's window
  # starts when a game is dropped on it.
  #
  # === Example
  #
  #   Lota::Fuser.new("Sample Game.lota", app: "Fuser.app", notices: "Fuser.app/Contents/Resources/app/NOTICES.txt",
  #     out: ".").call
  #   # => ["./Sample Game-arm64-darwin.tar.gz", "./Sample Game-arm64-darwin.dmg"]
  class Fuser
    # The error Fuser raises when it cannot make the app, with a message for
    # the person who dropped the game.
    class Error < StandardError; end

    # The argument that has the fuser's program make an app of the archive
    # after it, rather than open its window (Fuser.main).
    BUILD = "--build"

    # The folder, in the work folder, of the project Fuser writes.
    PROJECT = "project"

    # What a developer asks of the app, beyond what the game says of it.
    #
    # [identifier] String reverse-DNS name the system knows the app by, or
    #   +nil+ for a placeholder under Fuse::IDENTIFIER_PREFIX.
    # [app_version] String version of the app, or +nil+ for Fledge's.
    # [icon] String path of the app's icon files in the game, without their
    #   extension, or +nil+ for none.
    # [sign] String identity Fledge signs the app with, or +nil+.
    # [sign_command] String command Fledge signs a Windows app with, or
    #   +nil+.
    # [notarize] String notarytool profile Fledge has Apple notarize the
    #   app with, or +nil+.
    # [deb] Whether a Linux app comes as a <tt>.deb</tt> too.
    #
    # Make one with Fuser.options, which fills in DEFAULT_OPTIONS.
    class Options < ::Data.define(:identifier, :app_version, :icon, :sign, :sign_command, :notarize, :deb)
      # The installers the app asks Fledge for, of which Fledge makes
      # those for its system: a disk image, and a <tt>.deb</tt> when deb
      # asks for one.
      def installers
        ["dmg", *(deb ? ["deb"] : [])]
      end
    end

    # What each of Options is when it is not given.
    DEFAULT_OPTIONS = {
      identifier: nil,
      app_version: nil,
      icon: nil,
      sign: nil,
      sign_command: nil,
      notarize: nil,
      deb: false,
    }.freeze

    # Options with DEFAULT_OPTIONS for each that +given+ leaves out.
    #
    # === Example
    #
    #   Lota::Fuser.options(deb: true).identifier # => nil
    def self.options(**given)
      Options.new(**DEFAULT_OPTIONS, **given)
    end

    # Makes the game in one file that +arguments+ name into an app, from
    # inside the fuser whose entry script is in the folder +entry+, as that
    # script runs it when its program is given BUILD first: +arguments+ are
    # what CommandLine.parse reads. Prints each path Fledge wrote, one per
    # line, and returns 0, or prints what stood in the way and returns 1.
    # +fledge+ is as for #initialize.
    #
    # === Example
    #
    #   Lota::Fuser.main("Fuser.app/Contents/Resources/app", ["Sample Game.lota"]) # => 0
    def self.main(entry, arguments, out: $stdout, err: $stderr, fledge: nil)
      archive, folder, options = CommandLine.parse(arguments)
      fuser = new(archive, app: app_folder(entry), notices: File.join(entry, Notices::FILE),
        out: folder || File.dirname(archive), options:, fledge:)
      fuser.report(out, err)
      0
    rescue Error, Fuse::Error => error
      err.puts "lota fuser: #{error.message}"
      1
    end

    # The folder of the app <tt>fledge build</tt> wrote, as
    # <tt>fledge build --from</tt> takes it, whose entry script is in the
    # folder +entry+, its +app+ folder: on macOS the <tt>.app</tt> whose
    # <tt>Contents/Resources</tt> holds that folder, and elsewhere the
    # folder that holds it.
    #
    # === Example
    #
    #   Lota::Fuser.app_folder("/Applications/Fuser.app/Contents/Resources/app") # => "/Applications/Fuser.app"
    def self.app_folder(entry)
      contents = File.dirname(File.expand_path(entry))
      bundle = File.dirname(contents, 2)
      macos = File.basename(contents) == "Resources" && File.basename(File.dirname(contents)) == "Contents" && bundle.end_with?(".app")
      macos ? bundle : contents
    end

    # Prepares to make the game in the archive at +archive+ into an app.
    #
    # [app] String path of the fuser, the app the new one is built from.
    # [notices] String path of the fuser's notices, which the new app
    #   carries too.
    # [out] String folder Fledge writes the new app to.
    # [options] The Options of what the app is to be.
    # [fledge] The command that runs Fledge, as an Array of Strings: by
    #   default this Ruby, with the +fledge+ program of the Fledge in this
    #   bundle.
    def initialize(archive, app:, notices:, out:, options: Fuser.options, fledge: nil)
      @options = options
      @archive = File.expand_path(archive)
      @app = app
      @notices = notices
      @out = File.expand_path(out)
      @fledge = fledge
    end

    # Makes the app, and returns the paths Fledge reports, the archive
    # first. Raises Error when the archive or the build stands in the way,
    # saying which.
    def call
      Fuse::Signing.of(@options).check
      raise Error, "found no game at #{@archive}." unless File.file?(@archive)
      raise Error, "found no notices at #{@notices} to put in the app." unless File.file?(@notices)

      Dir.mktmpdir("lota-fuser-") do |work|
        game = unpack(File.join(work, "unpacked"))
        project = File.join(work, PROJECT)
        write_project(project, game, read_settings(game))
        build(project)
      end
    end

    # The <tt>fledge.kdl</tt> of the project for the app named +name+ of
    # the game whose identity is +identity+, as +options+ ask for it. Of
    # the installers it asks for, Fledge makes those for its system, so a
    # Windows app is left its archive, and a Linux app too unless it asks
    # for a <tt>.deb</tt>.
    #
    # === Example
    #
    #   puts Lota::Fuser.fledge_kdl("Sample Game", "SampleGame")
    #   # // Written by the Lota fuser.
    #   # name "Sample Game"
    #   # kind "windowed"
    #   # identifier "com.example.SampleGame"
    #   # ship-ignored "game/SampleGame" "NOTICES.txt"
    #   # installers "dmg"
    def self.fledge_kdl(name, identity, options = Fuser.options)
      nodes = Fuse.fledge_nodes(name, options.identifier || Fuse.placeholder_identifier(identity), Fuse.folder_name(identity),
        version: options.app_version, icon: options.icon)
      Fuse::Node.document("Written by the Lota fuser.", [*nodes, Fuse::Node.build("installers", *options.installers)])
    end

    # Opens the engine's filesystem with the archive as its source, as
    # the +lota+ program opens it (Lota::Boot), and unpacks the archive into
    # the folder +cache+ (Lota::Archive#unpack). Returns the folder of the
    # game.
    private def unpack(cache)
      unless Native::Filesystem.open?
        Native::Filesystem.open
        Native::Filesystem.init($PROGRAM_NAME)
      end
      begin
        Native::Filesystem.set_source(@archive)
      rescue RuntimeError
        nil
      end
      # The filesystem names a source it mounted in its own form, which may
      # not be the path given, and none that it could not mount, so
      # Lota::Boot#unpack asks only whether it names one.
      raise Error, "#{@archive} is not a game in one file: it cannot be read as a zip." if Filesystem.source.empty?

      Archive.new(@archive).unpack(cache)
    rescue Archive::Refused => e
      raise Error, e.message
    end

    # Makes the app, as call does, printing each path on +out+ and the
    # warning, if there is one, on +err+.
    def report(out, err)
      call.each { |path| out.puts path }
      said = warning
      err.puts "lota fuser: #{said}" if said
    end

    # What the game's conf.rb raised as call read it, or +nil+.
    attr_reader :conf_error

    # What to tell the person once call has made the app, or +nil+: that
    # the game's conf.rb raised, and the app shows that when it starts.
    def warning
      error = conf_error or return

      "the game's conf.rb raised #{error.class}: #{error.message}. " \
        "The app shows that error when it starts, as a fused LÖVE game shows an error in its conf.lua."
    end

    # The game's settings, as its conf.rb leaves them, read without opening
    # a window, or LÖVE's defaults when it raises, which conf_error then
    # holds.
    private def read_settings(game)
      @conf_error = nil
      Boot.new(game).read_settings
    rescue StandardError, ScriptError => e
      @conf_error = e
      Settings.new
    end

    # Writes the project in the folder +project+, with the game unpacked
    # in +game+ whose conf.rb leaves +settings+.
    private def write_project(project, game, settings)
      identity = Fuse.identity(settings, @archive)
      folder = Fuse.folder_name(identity)
      name = Fuse.app_name(settings, File.basename(@archive, File.extname(@archive)))
      FileUtils.mkdir_p(File.join(project, Fuse::GAME_FOLDER))
      File.rename(game, File.join(project, Fuse::GAME_FOLDER, folder))
      File.write(File.join(project, "fledge.kdl"), Fuser.fledge_kdl(name, identity, @options))
      File.write(File.join(project, "main.rb"), Fuse.entry_script(folder))
      FileUtils.cp(@notices, File.join(project, Notices::FILE))
    end

    # Runs <tt>fledge build --from</tt> on +project+, from the fuser, into
    # the folder of #initialize's +out+, and returns the paths it printed.
    # What Fledge says goes to this program's standard error.
    private def build(project)
      command = [*fledge, "build", "--from", @app, "--out", @out, *Fuse::Signing.of(@options).arguments, project]
      output = IO.popen({ "RUBYOPT" => "-rbundler/setup", "RUBYLIB" => nil }, command, &:read)
      status = $? #: Process::Status
      raise Error, "fledge build --from failed (exit status #{status.exitstatus}). Fledge says above why." unless status.success?

      output.lines(chomp: true)
    end

    # The command that runs Fledge.
    private def fledge
      @fledge || [RbConfig.ruby, Gem.bin_path("fledge", "fledge")]
    end
  end
end
