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
require_relative "fuse/signing"
require_relative "fuser/app_paths"
require_relative "fuser/command_line"
require_relative "fuser/gems"
require_relative "notices"

module Lota
  # Makes a game in one file, a <tt>.lota</tt>, into an app of its own,
  # inside the fuser app, an app Fledge built that ships Lota and Fledge
  # (doc/contributors/design/packaging.md, "A game in one file").
  #
  # The person who drops a game on the fuser may have no Ruby, no Bundler,
  # no Git, no compiler, and no network. So the fuser holds what a build
  # needs: Fledge, in the tools folder that <tt>build-tools</tt> in
  # its <tt>fledge.kdl</tt> gives it; the Lota gem it runs on, compiled for
  # its system, which Fledge puts in the new app as it is; its Gemfile and
  # lockfile, which ask for that gem alone; and, in DOWNLOADS, the files of
  # the runtime that Fledge would otherwise download (Fledge's
  # docs/how-to/build-from-an-app.md, at the tag Fuse::FLEDGE_REF names).
  # The new app runs only on the system it was made on.
  #
  # A game whose Gemfile asks for gems needs them in its app, and Gems
  # says which and writes the project for them. The fuser has the
  # Bundler of its Fledge lock the project (<tt>fledge bundle</tt>), and
  # Fledge gets the gems and compiles those that have to be. That needs
  # the network, and what the gems need. Every other game gets the
  # fuser's Gemfile, and Lota alone.
  #
  # Fuser turns the archive into that project, as Fledge leaves it to
  # the app it builds from: it unpacks the archive with Lota::Archive,
  # through the engine's filesystem, as the +lota+ program unpacks one,
  # and refuses what Lota::Archive refuses; reads the game's conf.rb
  # without opening a window (Lota::BootSequence#read_settings), or,
  # when it raises, leaves the settings LÖVE's defaults, as LÖVE starts
  # a game whose conf.lua raised with the name and identity it gave the
  # game before (boot.lua:394-396 and 440-442), so the app is made, as
  # fusing a LÖVE game runs none of its code, and shows the error when
  # it starts; and writes the project: the game, without its
  # <tt>.gitignore</tt> files, for which Fledge would run Git, in a
  # folder named for its identity (Fuse.folder_name), so it saves where
  # LÖVE's fused game saves (doc/contributors/design/game.md),
  # <tt>fledge.kdl</tt> with the app's name (Fuse.app_name) and a
  # placeholder identifier (Fuse.placeholder_identifier), the entry
  # script (Fuse.entry_script), and the app's notices, which are the
  # fuser's own, since the new app ships the very Lota gem the fuser
  # ships, at the same paths. Then it runs <tt>fledge build</tt> with a
  # cache in the work folder that starts with DOWNLOADS, so that the
  # build leaves nothing on the person's computer but the app. The app
  # comes as an archive and as the installer of its system, one of
  # INSTALLERS.
  #
  # The engine's filesystem takes one source in a process, and conf.rb
  # defines <tt>Lota.conf</tt>, so each archive is made into an app in a
  # process of its own: the fuser's own program, given BUILD, the archive,
  # and the folder to write to (Fuser.main), which the fuser's window
  # starts when a game is dropped on it.
  #
  # === Example
  #
  #   Lota::Fuser.new("Sample Game.lota", entry: "Fuser.app/Contents/Resources/app", out: ".").call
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

    # The folder, beside the fuser's entry script, of the files Fledge
    # downloads for a build, laid out as the +runtimes+ folder of its cache
    # is.
    DOWNLOADS = "downloads"

    # The installers the fuser asks Fledge for, of which Fledge makes the one
    # for its system: a disk image on macOS, a setup program on Windows, and
    # a Debian package on Linux.
    INSTALLERS = %w[dmg nsis deb].freeze

    # What a failed build of a game with gems adds on Windows: Fledge gets the
    # gems as it builds, so AppPaths can't see their files before.
    PATH_ADVICE = "\nWhen Fledge says that makensis failed opening a file, that file's path is too long for Windows: " \
      "make the app in a folder with a shorter path, such as C:\\Games."

    # What keeps Git from asking for a password that nobody is there to
    # give, and from waiting for a server that sends less than 1000 bytes a
    # second for a minute. Bundler and Fledge limit their own requests.
    GIT_LIMITS = { "GIT_TERMINAL_PROMPT" => "0", "GIT_HTTP_LOW_SPEED_LIMIT" => "1000", "GIT_HTTP_LOW_SPEED_TIME" => "60" }.freeze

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
    #
    # Make one with Fuser.options, which fills in DEFAULT_OPTIONS.
    class Options < ::Data.define(:identifier, :app_version, :icon, :sign, :sign_command, :notarize)
    end

    # What each of Options is when it is not given.
    DEFAULT_OPTIONS = {
      identifier: nil,
      app_version: nil,
      icon: nil,
      sign: nil,
      sign_command: nil,
      notarize: nil,
    }.freeze

    # Options with DEFAULT_OPTIONS for each that +given+ leaves out.
    #
    # === Example
    #
    #   Lota::Fuser.options(app_version: "1.0.0").identifier # => nil
    def self.options(**given)
      Options.new(**DEFAULT_OPTIONS, **given)
    end

    # Makes the game in one file that +arguments+ name into an app, from
    # inside the fuser whose entry script is in the folder +entry+, as that
    # script runs it when its program is given BUILD first: +arguments+ are
    # what CommandLine.parse reads. Prints each path Fledge wrote, one per
    # line, and returns 0, or prints what stood in the way and returns 1.
    # +fledge+, +gem_file+, and +windows+ are as for #initialize.
    #
    # === Example
    #
    #   Lota::Fuser.main("Fuser.app/Contents/Resources/app", ["Sample Game.lota"]) # => 0
    def self.main(entry, arguments, out: $stdout, err: $stderr, fledge: nil, gem_file: nil, windows: Gem.win_platform?)
      archive, folder, options = CommandLine.parse(arguments)
      fuser = new(archive, entry:, out: folder || File.dirname(archive), options:, fledge:, gem_file:, windows:)
      fuser.report(out, err)
      0
    rescue Error, Fuse::Error => error
      err.puts "lota fuser: #{error.message}"
      1
    end

    # The path of the Fledge in the fuser whose entry script is in the
    # folder +entry+: in the +tools+ folder beside it.
    #
    # === Example
    #
    #   Lota::Fuser.fledge_program("/opt/Fuser/app", windows: false) # => "/opt/Fuser/tools/fledge/fledge"
    def self.fledge_program(entry, windows: Gem.win_platform?)
      File.join(File.dirname(File.expand_path(entry)), "tools", "fledge", windows ? "fledge.exe" : "fledge")
    end

    # Prepares to make the game in the archive at +archive+ into an app.
    #
    # [entry] String path of the folder of the fuser's entry script, which
    #   holds its Gemfile, its lockfile, its notices, and DOWNLOADS, all of
    #   which go into the build.
    # [out] String folder Fledge writes the new app to.
    # [options] The Options of what the app is to be.
    # [fledge] The command that runs Fledge, as an Array of Strings: by
    #   default the Fledge in the fuser (Fuser.fledge_program).
    # [gem_file] String path of the Lota gem's file: by default the one the
    #   fuser keeps of the gem it runs on.
    # [windows] Whether the app is for Windows, whose limit on a path's
    #   length applies (AppPaths).
    def initialize(archive, entry:, out:, options: Fuser.options, fledge: nil, gem_file: nil, windows: Gem.win_platform?)
      @options = options
      @archive = File.expand_path(archive)
      @entry = entry
      @out = File.expand_path(out)
      @fledge = fledge || [Fuser.fledge_program(entry)]
      @gem_file = gem_file
      @windows = windows
    end

    # Makes the app, and returns the paths Fledge reports, the archive
    # first. Raises Error when the archive or the build stands in the way,
    # saying which.
    def call
      Fuse::Signing.of(@options).check
      raise Error, "found no game at #{@archive}." unless File.file?(@archive)
      raise Error, "found no notices at #{notices} to put in the app." unless File.file?(notices)

      Dir.mktmpdir("lota-fuser-") do |work|
        game = unpack(File.join(work, "unpacked"))
        check_main(game)
        gems = read_gems(game)
        project = File.join(work, PROJECT)
        settings = read_settings(game)
        error = conf_error
        gems&.check_conf(error) if error
        cache = fill_cache(File.join(work, "cache"))
        gems ? gems.write(project, at: Fuser.place(settings, @archive)) : copy_bundle(project)
        cache_lota(project)
        write_project(project, game, settings)
        check_paths(project, settings)
        lock(gems, project, cache) if gems
        build(project, cache, advice: gems && "#{gems.build_advice}#{PATH_ADVICE if @windows}")
      end
    end

    # The <tt>fledge.kdl</tt> of the project for the app named +name+ of
    # the game whose identity is +identity+, as +options+ ask for it.
    #
    # === Example
    #
    #   puts Lota::Fuser.fledge_kdl("Sample Game", "SampleGame")
    #   # // Written by the Lota fuser.
    #   # name "Sample Game"
    #   # kind "windowed"
    #   # identifier "com.example.SampleGame"
    #   # ship-ignored "game/SampleGame" "NOTICES.txt"
    #   # installers "dmg" "nsis" "deb"
    def self.fledge_kdl(name, identity, options = Fuser.options)
      nodes = Fuse.fledge_nodes(name, options.identifier || Fuse.placeholder_identifier(identity), Fuse.folder_name(identity),
        version: options.app_version, icon: options.icon)
      Fuse::Node.document("Written by the Lota fuser.", [*nodes, Fuse::Node.build("installers", *INSTALLERS)])
    end

    # Where the project has the game in the archive at the path +archive+,
    # whose conf.rb leaves +settings+: a folder named for its identity.
    def self.place(settings, archive)
      File.join(Fuse::GAME_FOLDER, Fuse.folder_name(Fuse.identity(settings, archive)))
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
      # Lota::BootSequence#unpack asks only whether it names one.
      raise Error, "#{@archive} is not a game in one file: it cannot be read as a zip." if Filesystem.source.empty?

      Archive.new(@archive).unpack(cache)
    rescue Archive::Refused => e
      raise Error, e.message
    end

    # Raises Error unless main.rb is at the top of the game unpacked in
    # +game+, saying what to compress instead.
    private def check_main(game)
      # Dir.children, since File.file? would find Main.rb where the system
      # ignores case, and the app may run where it doesn't.
      names = Dir.children(game)
      return if names.include?("main.rb") && File.file?(File.join(game, "main.rb"))

      # Not __MACOSX, which macOS adds to a zip of a folder.
      folder = names.sort.find { |name| name != "__MACOSX" && File.file?(File.join(game, name, "main.rb")) }
      advice = if folder
        ": main.rb is in its folder #{folder.inspect}. Compress what is in that folder, not the folder,"
      else
        ". In your game's folder, select main.rb and the rest of the game, compress them,"
      end
      raise Error, "#{File.basename(@archive)} has no main.rb at its top#{advice} and end the new file's name in .lota."
    end

    # The gems the game unpacked in +game+ needs in its app beside Lota, or
    # +nil+ when it needs none. Raises Error when it needs what this
    # computer or its lockfile lacks.
    private def read_gems(game)
      return unless File.file?(File.join(game, "Gemfile"))

      gems = Gems.new(game, File.basename(@archive))
      gems.check
      gems unless gems.names.empty?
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
      BootSequence.new(game).read_settings
    rescue StandardError, ScriptError => e
      @conf_error = e
      Settings.new
    end

    # Writes the project in the folder +project+, with the game unpacked
    # in +game+ whose conf.rb leaves +settings+. The app of a game with a
    # Gemfile leaves out the folders of Fuse::LEFT_OUT.
    private def write_project(project, game, settings)
      identity = Fuse.identity(settings, @archive)
      name = app_name(settings)
      place = Fuser.place(settings, @archive)
      FileUtils.rm_rf(Fuse::LEFT_OUT.map { |path| File.join(game, path) }) if File.file?(File.join(game, "Gemfile"))
      FileUtils.mkdir_p(File.join(project, Fuse::GAME_FOLDER))
      File.rename(game, File.join(project, place))
      File.write(File.join(project, "fledge.kdl"), Fuser.fledge_kdl(name, identity, @options))
      File.write(File.join(project, "main.rb"), Fuse.entry_script(File.basename(place)))
      FileUtils.cp(notices, File.join(project, Notices::FILE))
      Fuse.drop_gitignores(project)
    end

    # The app's name, from the game whose conf.rb leaves +settings+.
    private def app_name(settings)
      Fuse.app_name(settings, File.basename(@archive, File.extname(@archive)))
    end

    # On Windows, raises Error when the app of the project in the folder
    # +project+, whose conf.rb leaves +settings+, would have too long a path,
    # before Fledge builds. The new app has the runtime that the fuser has, in
    # the folder +ruby+ beside its program's.
    private def check_paths(project, settings)
      return unless @windows

      folder = File.join(@out, "#{app_name(settings)}-#{Fuse.platform_name(Fuse.this_platform)}")
      AppPaths.check(folder, { "app" => project, "ruby" => File.join(File.dirname(@entry), "ruby") },
        archive: File.basename(@archive))
    end

    # The path of the fuser's notices, which the new app carries too.
    private def notices
      File.join(@entry, Notices::FILE)
    end

    # Gives the project in the folder +project+ the fuser's gems: its
    # Gemfile, and its lockfile, which has the SHA-256 of the gem's file
    # that cache_lota puts in <tt>vendor/cache</tt>. So nothing is left for
    # Bundler to do, and Fledge finds the gem on no server.
    private def copy_bundle(project)
      FileUtils.mkdir_p(project)
      FileUtils.cp(%w[Gemfile Gemfile.lock].map { |name| File.join(@entry, name) }, project)
    end

    # Puts the fuser's Lota gem in the <tt>vendor/cache</tt> of the project in
    # the folder +project+.
    private def cache_lota(project)
      cache = File.join(project, "vendor", "cache")
      FileUtils.mkdir_p(cache)
      FileUtils.cp(lota_gem, cache)
    end

    # The path of the Lota gem's file.
    private def lota_gem
      @gem_file ||= Fuse.installed_gem(Fuse.this_platform)
    end

    # Has the Bundler of the fuser's Fledge lock +gems+, the game's, for the
    # project in the folder +project+, with +cache+ in place of the person's.
    private def lock(gems, project, cache)
      warn gems.announcement
      gems.lock do |words|
        system(environment(project, cache), *@fledge, "bundle", *words, chdir: project, out: :err)
        status = $? #: Process::Status
        status.exitstatus || 1
      end
      Fuse::GameGems.pin(project, lota_gem)
    end

    # What Fledge, and the Bundler and Git that it runs, read from the
    # environment for the project in the folder +project+: no bundle but the
    # project's, and +cache+ for all that they keep.
    private def environment(project, cache)
      Fuse.environment(project).merge(GIT_LIMITS, "XDG_CACHE_HOME" => cache, "BUNDLE_USER_CACHE" => File.join(cache, "bundler"))
    end

    # Makes +folder+ a cache for Fledge, with the fuser's DOWNLOADS in it,
    # and returns it.
    private def fill_cache(folder)
      FileUtils.mkdir_p(File.join(folder, "fledge"))
      FileUtils.cp_r(File.join(@entry, DOWNLOADS), File.join(folder, "fledge", "runtimes"))
      folder
    end

    # Runs <tt>fledge build</tt> on +project+ into the folder of
    # #initialize's +out+, with +cache+ in place of the person's, and
    # returns the paths it printed. What Fledge says goes to this program's
    # standard error. Raises Error, with +advice+ if there is any, when it
    # fails.
    private def build(project, cache, advice: nil)
      command = [*@fledge, "build", "--out", @out, *Fuse::Signing.of(@options).arguments, project]
      output = IO.popen(environment(project, cache), command, &:read)
      status = $? #: Process::Status
      raise Error, "fledge build failed (exit status #{status.exitstatus}). Fledge says above why.#{advice}" unless status.success?

      output.lines(chomp: true)
    end
  end
  private_constant :Fuser
end
