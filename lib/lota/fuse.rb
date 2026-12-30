# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "digest"
require "fileutils"
require "rbconfig"
require "rubygems/package"
require "tmpdir"
require_relative "fuse/fledge"
require_relative "fuse/lockfile"
require_relative "fuse/node"
require_relative "fuse/signing"
require_relative "notices"

module Lota
  # Turns a game folder into an app a player runs without Ruby, as LÖVE
  # fuses a game into its own executable (doc/contributors/design/packaging.md).
  #
  # A player of a Lota game has no Ruby, no Lota, and no LÖVE. Fledge
  # (github.com/setdef/Fledge) packages a Ruby program with a Ruby of its
  # own, but it builds a project, with a Gemfile, a lockfile, and an entry
  # script, and a game folder is none of those.
  #
  # Fuse writes that project and has Fledge build it. It reads the game's
  # name and <tt>t.identity</tt> from conf.rb without opening a window
  # (Lota::Boot#read_settings), copies the game into a folder named for
  # its identity, so the fused game saves where LÖVE's fused game saves
  # (doc/contributors/design/game.md), writes a Gemfile that pins Lota to this
  # version, puts the installed Lota gem in the project's <tt>vendor/cache</tt>,
  # since Lota is not on RubyGems.org, writes <tt>fledge.kdl</tt> and an
  # entry script that turns YJIT on where the runtime has it, boots the
  # game fused, and starts it again when it restarts (Lota::Restart),
  # locks the bundle, writes the app's notices, and runs
  # <tt>fledge build</tt>. Fledge builds for the computer it runs on, so
  # each platform's app is built on that platform.
  #
  # Fledge is a gem that holds a whole app, its Ruby included, so it needs
  # no other gem and compiles nothing to install. It runs from a Gemfile of
  # its own, beside the project, which pins it to FLEDGE_REF
  # (Fuse::Fledge). Fledge reads the project's Gemfile and lockfile
  # itself, fetches each gem the app ships, checked against the
  # lockfile's checksum, and compiles those it ships with an extension
  # for the app's Ruby. The app ships the default group of the game's
  # Gemfile, and the groups that Bundler's +with+ setting for the game's
  # folder names. So Bundler only locks the project and installs none of
  # the game's gems: a development gem with a C extension never compiles,
  # and Fledge, in no Gemfile of the project's, is none of the gems the
  # app ships.
  #
  # The notices (Lota::Notices) are a file, NOTICES.txt, at the top of the
  # project, which Fledge puts in the app's +app+ folder: Lota's own
  # license statement, then each library the Lota gem the app ships
  # carries, as that gem's manifest names them, with their licenses, and
  # the text of each license. They come from that very gem, so they name
  # what this platform's app holds, and a gem without its manifest stops
  # the build. Nothing in Fuse's options changes them.
  #
  # A game with a Gemfile ships the gems it locks. Its Gemfile.lock must
  # lock this platform and, if it locks Lota, this version of it
  # (Lockfile). The project's Gemfile evaluates the game's, and adds Lota
  # if the game's does not ask for it; the project starts from
  # the game's lockfile, locked for this platform alone, and from the
  # gems in the game's <tt>vendor/cache</tt> but those built for other
  # platforms, so Bundler keeps the versions the game was made with and
  # Fledge ships them, compiling those with extensions for its runtime.
  #
  # The Lota that the app ships is always the one that fuses it. The gem
  # +lota+ that developers install holds Lota's whole app, its Ruby
  # included, and has the name, version, and platform of the gem inside it
  # that Fuse ships (doc/contributors/design/packaging.md, "One name, two
  # gems"). So a gem of Lota's in the game's <tt>vendor/cache</tt> stays
  # behind, and the project's lockfile has the checksum of the gem that the
  # project holds, whatever the game's lockfile or a gem server says.
  #
  # The app leaves out the paths of LEFT_OUT, and those that match a
  # pattern of Options#exclude (<tt>--exclude</tt>), each of which is a
  # glob relative to the game's folder, matched as File.fnmatch does with
  # File::FNM_PATHNAME, so that <tt>*</tt> stays within a folder and
  # <tt>**/</tt> crosses folders, File::FNM_EXTGLOB, for
  # <tt>{a,b}</tt>, and File::FNM_DOTMATCH, so that <tt>*</tt> and
  # <tt>**</tt> match dotfiles too, as someone who writes
  # <tt>assets/*</tt> means them. A path that matches is left out whole,
  # with everything in it if it is a folder, so <tt>server</tt> leaves out
  # the folder +server+ at the top of the game, and <tt>test/**</tt>,
  # which fnmatch reads as everything in +test+, leaves +test+ itself
  # empty. A pattern that ends in a slash matches folders only. A pattern
  # that matches nothing is reported and does not stop the build. An
  # exclusion that would leave out conf.rb or main.rb, which the game
  # needs to start, or the file the game's Gemfile reads its Ruby version
  # from (its <tt>ruby file:</tt> line), which Bundler reads as it locks
  # the project, stops it with an Error, before anything is written. Fuse
  # reads no file of patterns.
  #
  # Use it through <tt>lota fuse</tt>.
  #
  # === Example
  #
  #   options = Lota::Fuse.options(identifier: "com.example.SampleGame")
  #   Lota::Fuse.new("games/sample_game", options).call
  #   # => ["/home/me/dist/Sample Game-x86_64-linux.tar.gz", ...]
  class Fuse
    # The error Fuse raises when it cannot build, with a message for the
    # person who ran it.
    class Error < StandardError; end

    # What <tt>lota fuse</tt>'s options ask for.
    #
    # [out] String folder, relative to the working directory, where Fledge
    #   writes the app and Fuse writes the project it builds from.
    # [sign] String identity Fledge signs the app with (its
    #   <tt>--sign</tt>), or +nil+ for none.
    # [sign_command] String command Fledge signs a Windows app with, in
    #   place of +sign+ (its <tt>--sign-command</tt>), or +nil+, when
    #   Fledge signs a Windows app with FLEDGE_SIGN_COMMAND if that is set
    #   and +sign+ is +nil+ too. Fledge refuses it for any other system.
    # [notarize] String name of the keychain profile, which
    #   <tt>xcrun notarytool store-credentials</tt> stored, that Fledge
    #   has Apple notarize the app with after +sign+ signs it (its
    #   <tt>--notarize</tt>), or +nil+ for none. Fledge refuses it for any
    #   system but macOS, and with an ad hoc +sign+.
    # [identifier] String reverse-DNS name the system knows the app by, or
    #   +nil+ for a placeholder under IDENTIFIER_PREFIX.
    # [app_version] String version of the app, or +nil+ for Fledge's
    #   default. A game's <tt>t.version</tt> names the version of LÖVE it
    #   was written for, so it never becomes the app's
    #   (doc/contributors/design/packaging.md).
    # [icon] String path of the app's icon files in the game's folder,
    #   without their extension, as Fledge names them (<tt>icons/icon</tt>
    #   for <tt>icons/icon.icns</tt>, <tt>icons/icon.ico</tt>, and
    #   <tt>icons/icon-16.png</tt> and the other sizes), or +nil+ for none.
    # [exclude] Array of String patterns for paths the app leaves out, in
    #   addition to LEFT_OUT. See Fuse for how they match.
    #
    # Fuse refuses +sign+ with +sign_command+, and +notarize+ without
    # +sign+, before it writes anything, as Fledge refuses them as it reads
    # its command line; what Fledge refuses only as it builds, it says
    # itself.
    #
    # Make one with Fuse.options, which fills in DEFAULT_OPTIONS.
    class Options < ::Data.define(:out, :sign, :sign_command, :notarize, :identifier, :app_version, :icon, :exclude)
    end

    # The exclusions of an Options that is given none.
    NO_PATTERNS = Array.new(0, "").freeze

    # What each of Options is when <tt>lota fuse</tt> is not given it.
    DEFAULT_OPTIONS = {
      out: "dist",
      sign: nil,
      sign_command: nil,
      notarize: nil,
      identifier: nil,
      app_version: nil,
      icon: nil,
      exclude: NO_PATTERNS,
    }.freeze

    # Options with DEFAULT_OPTIONS for each that +given+ leaves out.
    #
    # === Example
    #
    #   Lota::Fuse.options(identifier: "com.example.Pong").out # => "dist"
    def self.options(**given)
      Options.new(**DEFAULT_OPTIONS, **given)
    end

    # The tag of the release of Fledge the project builds with. Its
    # runtimes contain the Ruby Lota's gems are built on, from
    # outfit-rb/builds (doc/contributors/design/packaging.md, "The
    # runtime"), so this moves with the release of outfit-rb/builds in
    # <tt>mise.toml</tt> and with Fledge::LOCKFILE
    # (doc/contributors/development.md, "Moving Ruby's pin").
    FLEDGE_REF = "v0.37.1"

    # The environment variable that names another FLEDGE_REF, such as a
    # newer release.
    FLEDGE_REF_VARIABLE = "LOTA_FLEDGE_REF"

    # What FLEDGE_REF_VARIABLE may name: a release's tag, or its number.
    FLEDGE_RELEASE = /\Av?\d+\.\d+\.\d+\z/

    # The first parts of the placeholder identifier given to a game built
    # without <tt>--identifier</tt>: example.com is reserved for examples
    # (RFC 2606), so it names no one's app.
    IDENTIFIER_PREFIX = "com.example"

    # The platforms Lota publishes a precompiled gem for.
    PLATFORMS = %w[arm64-darwin x86_64-linux-gnu aarch64-linux-gnu x64-mingw-ucrt aarch64-mingw-ucrt].freeze

    # The folder, in the project and so in the app, that holds the folder
    # named for the game's identity, so that no identity meets a name the
    # project's own files or Fledge's take.
    GAME_FOLDER = "game"

    # The folder in Options#out that holds the project Fuse writes.
    PROJECT_FOLDER = "fuse-project"

    # The folder in Options#out that holds the Gemfile Fledge runs from,
    # beside the project rather than in it, since everything in the
    # project goes into the app.
    TOOLS_FOLDER = "fuse-tools"

    # The name LÖVE gives a game whose conf sets no title, which the app is
    # not given: it takes the game folder's name instead.
    UNTITLED = "Untitled"

    # Characters no folder name may hold on Windows, macOS, or Linux.
    UNSAFE = %r{[\x00-\x1f<>:"/\\|?*]}

    # Names Windows reserves for devices, which no folder may take.
    RESERVED = /\A(con|prn|aux|nul|com\d|lpt\d)(\..*)?\z/i

    # The folders of a game that its app leaves out, as Fledge leaves them
    # out of a project it builds (its README, Usage): its Git repository
    # and Bundler's, which hold no game.
    LEFT_OUT = %w[.git .bundle vendor/bundle vendor/cache].freeze

    # The file name of any gem of Lota's.
    LOTA_GEM = /\Alota-\d.*\.gem\z/

    # The files of a game that an exclusion may not leave out.
    REQUIRED = %w[conf.rb main.rb].freeze

    # A Gemfile's line that has Bundler read the Ruby version from a file,
    # as <tt>ruby file: ".ruby-version"</tt>, with the file's name second.
    VERSION_FILE = /^[ \t]*ruby\b[ \t(]*(?:file:|:file[ \t]*=>)[ \t]*(["'])(.+?)\1/

    # The flags with which Options#exclude patterns match.
    EXCLUDE_FLAGS = File::FNM_PATHNAME | File::FNM_EXTGLOB | File::FNM_DOTMATCH

    # The most paths that Fuse names when it says what it left out.
    NAMED_LEFT_OUT = 10

    # Prepares to fuse the game in the folder +path+.
    #
    # [path] String path of the game's folder.
    # [options] The Options <tt>lota fuse</tt> was given.
    # [platform] The String RubyGems platform to build for, which is this
    #   computer's (Fuse.this_platform), since Fledge builds for the
    #   computer it runs on.
    # [gem_file] String path of the Lota gem to ship, or +nil+ for the one
    #   RubyGems installed for this platform (Fuse.installed_gem).
    # [bundle] The command that runs Bundler, as an Array of Strings: by
    #   default this Ruby's, so the app gets the Ruby that runs this, with
    #   the Bundler the +bundle+ command runs in the game's folder.
    def initialize(path, options = Fuse.options, platform: Fuse.this_platform, gem_file: nil, bundle: nil)
      @directory = File.expand_path(path)
      @options = options
      @platform = platform
      @gem_file = gem_file
      @bundle = bundle
      @left_out = [] #: Array[String]
      @matched = [] #: Array[String]
    end

    # Writes the project and builds it with <tt>fledge build</tt>,
    # printing each path Fledge reports as it reports it, and returns
    # them. Raises Error when the game, this computer, or a step of the
    # build stands in the way, saying which.
    def call
      check_game
      check_exclude
      Signing.of(@options).check
      platform = lota_platform
      locked = read_lockfile(platform)
      gem = @gem_file || Fuse.installed_gem(@platform)
      bundle = @bundle || bundler
      fledge = Fledge.new(tools, ref: Fuse.fledge_ref)
      write_project(read_settings, gem, locked)
      report_left_out
      fledge.write
      lock_commands(locked, platform).each do |command|
        run(bundle, *command, folder: project, step: "Locking the project's gems", why: LOCKING)
      end
      pin_lota(File.basename(gem, ".gem").delete_prefix("lota-"), Digest::SHA256.file(gem).hexdigest)
      warn "lota fuse: #{fledge.announcement}"
      run(bundle, "install", folder: tools, step: "Installing Fledge", why: fledge.advice, settings: fledge.settings)
      write_notices(File.join(project, "vendor", "cache", File.basename(gem)))
      buildable { |folder| build(bundle, folder, fledge.settings, why: locked ? COMPILER : nil) }
    end

    # What Fuse says when Bundler cannot lock the project: Bundler says
    # why, and it reads each gem's checksum from the gem servers the
    # Gemfile names (Bundler::Definition#add_checksums).
    LOCKING = "Bundler says above why. It asks the gem servers the Gemfile names for each gem's checksum, which needs " \
      "the network."

    # Where a C compiler comes from on each system.
    COMPILERS = "on macOS, Xcode's command line tools (xcode-select --install); on Linux, a C compiler and make (sudo apt " \
      "install build-essential on Debian and Ubuntu); on Windows, MSYS2's toolchain (doc/guide/windows.md)."

    # What Fuse says when Fledge cannot build a game that has gems: Fledge
    # says why, and the usual reason is a gem with a C extension that does
    # not compile on this computer for Fledge's runtime.
    COMPILER = "Fledge says above why. A gem with a C extension compiles on this computer, which needs a C compiler: #{COMPILERS}"

    # The folder Fledge writes the app to, as an absolute path.
    def out
      File.expand_path(@options.out)
    end

    # The folder of the project Fuse writes, as an absolute path.
    def project
      File.join(out, PROJECT_FOLDER)
    end

    # The folder of the Gemfile Fledge runs from, as an absolute path.
    def tools
      File.join(out, TOOLS_FOLDER)
    end

    # This computer's RubyGems platform, such as <tt>"arm64-darwin-24"</tt>.
    def self.this_platform
      Gem.platforms.last.to_s
    end

    # The path of the Lota gem of this version that RubyGems installed for
    # +platform+, from the cache in each of RubyGems' folders where it
    # keeps the gem files it installed. Raises Error when there is none, as
    # when Lota runs from its own source.
    def self.installed_gem(platform)
      name = "lota-#{VERSION}-#{platform_name(platform)}.gem"
      found = Gem.path.map { |folder| File.join(folder, "cache", name) }.find { |file| File.file?(file) }
      return found if found

      raise Error, "found no installed lota-#{VERSION} gem for #{platform}. Install Lota's gem for this platform " \
        "from its release (gem install lota-#{VERSION}-PLATFORM.gem) and run lota fuse from it."
    end

    # The folder name, in the project's GAME_FOLDER, for a game whose
    # identity is +identity+: the identity, with every character no
    # system's folder name may hold an underscore, without trailing dots
    # and spaces, which Windows drops, and with an underscore after a name
    # Windows reserves. A game that sets <tt>t.identity</tt> saves under it
    # whatever its folder is called, so only a game that does not, whose
    # identity is already its folder's name, depends on this name.
    #
    # === Example
    #
    #   Lota::Fuse.folder_name("Sample Game: Deluxe") # => "Sample Game_ Deluxe"
    def self.folder_name(identity)
      name = identity.gsub(UNSAFE, "_").sub(/[. ]+\z/, "")
      name = "#{name}_" if RESERVED.match?(name)
      name.empty? ? "lotagame" : name
    end

    # The placeholder identifier for a game whose identity is +identity+:
    # IDENTIFIER_PREFIX, then the identity's letters and digits with a
    # hyphen for each run of anything else, as an identifier allows.
    #
    # === Example
    #
    #   Lota::Fuse.placeholder_identifier("sample_game") # => "com.example.sample-game"
    def self.placeholder_identifier(identity)
      part = identity.gsub(/[^A-Za-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")[0, 100].to_s.delete_suffix("-")
      "#{IDENTIFIER_PREFIX}.#{part.empty? ? 'lotagame' : part}"
    end

    # The name of the platform in PLATFORMS that the RubyGems platform
    # +platform+ is, such as <tt>"arm64-darwin"</tt> for a Mac's
    # <tt>"arm64-darwin-24"</tt> and <tt>"x86_64-linux-gnu"</tt> for
    # <tt>"x86_64-linux"</tt>, as RubyGems matches a gem's platform, or
    # +nil+ when Lota has no gem for it.
    def self.platform_name(platform)
      PLATFORMS.find do |name|
        platform == name || platform.start_with?("#{name}-") || platform == name.delete_suffix("-gnu")
      end
    end

    # The tag of the release of Fledge to build with: FLEDGE_REF, or that of
    # the release FLEDGE_REF_VARIABLE names, by its tag or its number.
    # Raises Error when what it names is no release's.
    def self.fledge_ref(env = ENV.to_h)
      ref = env[FLEDGE_REF_VARIABLE].to_s.strip
      return FLEDGE_REF if ref.empty?
      return "v#{ref.delete_prefix('v')}" if ref.match?(FLEDGE_RELEASE)

      raise Error, "#{FLEDGE_REF_VARIABLE} is #{ref}, which is no release of Fledge. Give the number of one that " \
        "#{Fledge::SERVER}/gems/fledge lists, such as #{FLEDGE_REF.delete_prefix('v')}."
    end

    # The number of the release of Fledge to build with, as RubyGems.org has
    # it: that of fledge_ref.
    #
    # === Example
    #
    #   Lota::Fuse.fledge_version({ "LOTA_FLEDGE_REF" => "v0.37.0" }) # => "0.37.0"
    def self.fledge_version(env = ENV.to_h)
      fledge_ref(env).delete_prefix("v")
    end

    private def check_game
      raise Error, "found no game folder at #{@directory}." unless File.directory?(@directory)
      raise Error, "#{@directory} has no main.rb, so there is no game to fuse." unless File.file?(File.join(@directory, "main.rb"))
      return unless out == @directory || [project, tools].any? { |folder| "#{@directory}/".start_with?(File.join(folder, "")) }

      raise Error, "--out can't be the game's own folder, #{@options.out}; choose one beside or inside it."
    end

    # Raises Error when an exclusion would leave out a file of REQUIRED,
    # or the game's version file (#version_file), or a folder that holds
    # it.
    private def check_exclude
      needed = REQUIRED.to_h { |name| [name, "which the game needs to start"] }
      version = version_file
      needed[version] = "which the game's Gemfile reads its Ruby version from as lota fuse locks the game's gems" if version
      @options.exclude.each do |pattern|
        file, why = needed.find { |name, _| leaves_out?(pattern, name) }
        next unless file

        raise Error, "--exclude #{pattern} would leave out #{file}, #{why}"
      end
    end

    # The path, relative to the game's folder, of the file the game's
    # Gemfile reads its Ruby version from, as its <tt>ruby file:</tt> line
    # names it (Bundler's RubyDsl#ruby), or +nil+ for a game whose Gemfile
    # has no such line, which has no Gemfile, or whose file is outside its
    # folder. It is read from the Gemfile's text, with VERSION_FILE, rather
    # than by evaluating the Gemfile, which would run the game's code in
    # this program before anything else checks it.
    private def version_file
      gemfile = File.join(@directory, "Gemfile")
      return unless File.file?(gemfile)

      name = File.read(gemfile).scrub[VERSION_FILE, 2]
      return unless name

      path = File.expand_path(name, @directory)
      path.delete_prefix("#{@directory}/") if path.start_with?("#{@directory}/")
    end

    # Whether +pattern+ leaves out the file +relative+: the file itself, or
    # a folder that holds it.
    private def leaves_out?(pattern, relative)
      return true if excludes?(pattern, relative, directory: false)

      folder = File.dirname(relative)
      until folder == "."
        return true if excludes?(pattern, folder, directory: true)

        folder = File.dirname(folder)
      end
      false
    end

    # Whether +pattern+ matches the path +relative+, a folder's if
    # +directory+.
    private def excludes?(pattern, relative, directory:)
      return false if pattern.end_with?("/") && !directory

      File.fnmatch(pattern.delete_prefix("./").chomp("/"), relative, EXCLUDE_FLAGS)
    end

    # Says which paths of the game were left out by Options#exclude, and
    # warns of each pattern that matched none.
    private def report_left_out
      @options.exclude.each do |pattern|
        warn "lota fuse: --exclude #{pattern} matched nothing in the game's folder." unless @matched.include?(pattern)
      end
      return if @left_out.empty?

      named = @left_out.sort.first(NAMED_LEFT_OUT).join(", ")
      more = @left_out.size - NAMED_LEFT_OUT
      named += ", and #{more} more" if more.positive?
      puts "Left out #{@left_out.size} #{(@left_out.size == 1) ? 'path' : 'paths'} of the game: #{named}"
    end

    # The game's settings, as its conf.rb leaves them, read without
    # opening a window.
    private def read_settings
      Boot.new(@directory).read_settings
    rescue StandardError, ScriptError => e
      raise Error, "#{File.join(@directory, 'conf.rb')} raised #{e.class}: #{e.message}"
    end

    # The platform of PLATFORMS this computer is. Raises Error when Lota has
    # no gem for it.
    private def lota_platform
      name = Fuse.platform_name(@platform)
      return name if name

      raise Error, "Lota has no gem for #{@platform}, so it cannot fuse a game here. " \
        "It builds on #{PLATFORMS.join(', ')}."
    end

    # The game's Gemfile.lock, read, or +nil+ for a game without a Gemfile.
    # Raises Error when there is a Gemfile but no lockfile, or the lockfile
    # does not lock +platform+, or locks a Lota other than this one.
    private def read_lockfile(platform)
      gemfile = File.join(@directory, "Gemfile")
      return unless File.file?(gemfile)

      path = "#{gemfile}.lock"
      unless File.file?(path)
        raise Error, "#{gemfile} has no Gemfile.lock beside it, so lota fuse can't tell which versions of its gems the game " \
          "runs with. Run bundle install in #{@directory}, then fuse again."
      end
      Lockfile.read(path).tap { |locked| check_lockfile(locked, path, platform) }
    end

    private def check_lockfile(locked, path, platform)
      unless locked.covers?(platform)
        raise Error, "#{path} locks no gems for #{platform}, the platform this app is built for. Run bundle lock " \
          "--add-platform #{platform} in #{@directory}, with each gem that platform needs in its vendor/cache, then fuse again."
      end
      versions = locked.versions("lota")
      return if (versions - [VERSION]).empty?

      raise Error, "#{path} locks lota #{versions.join(', ')}, and this is lota fuse #{VERSION}. Fuse the game with the Lota it " \
        "locks, or move it to #{VERSION}: put lota-#{VERSION}-#{platform}.gem in its vendor/cache and run bundle update lota " \
        "in #{@directory}."
    end

    # Yields the folder to build the project in, and returns what the block
    # returns. That is the project's, but on a computer with no Git, a copy
    # of it in a temporary folder. Fledge asks Git what the project
    # ignores where a <tt>.gitignore</tt> is in it, or a repository around
    # it, and stops when it can't. The app ships what the game ignores
    # (Fuse.fledge_nodes), so a copy in no repository, without those files,
    # makes the same app and leaves nothing to ask.
    private def buildable
      return yield(project) if git?

      Dir.mktmpdir("lota-fuse-") do |work|
        copy = File.join(work, PROJECT_FOLDER)
        FileUtils.cp_r(project, copy, preserve: true)
        Fuse.drop_gitignores(copy)
        yield copy
      end
    end

    # Whether Git runs here. A Mac without Apple's command line tools has a
    # <tt>/usr/bin/git</tt> that only offers to install them, and
    # xcode-select tells whether they are there without the offer.
    private def git?
      git = executable("git")
      return false unless git
      return true unless git == "/usr/bin/git" && @platform.include?("darwin")

      system("/usr/bin/xcode-select", "--print-path", out: File::NULL, err: File::NULL) ? true : false
    end

    # Deletes each <tt>.gitignore</tt> in +folder+ and the folders in it.
    def self.drop_gitignores(folder)
      Dir.glob("**/.gitignore", File::FNM_DOTMATCH, base: folder).each { |name| File.delete(File.join(folder, name)) }
    end

    # Writes the app's notices into the project (Lota::Notices), from the
    # Lota gem it ships, at +gem+: its manifest and license texts, with the
    # paths where Fledge puts that gem in the app. Raises Error when the
    # gem has no manifest.
    private def write_notices(gem)
      Dir.mktmpdir("lota-fuse-notices-") do |dir|
        package = Gem::Package.new(gem)
        package.extract_files(dir, Notices::MANIFEST)
        package.extract_files(dir, "#{Notices::LICENSES}/*")
        notices = Notices.read(dir, platform: lota_platform, gem_folder: gem_folder(File.basename(gem, ".gem")))
        File.write(File.join(project, Notices::FILE), notices.text)
      end
    rescue Notices::Error => e
      raise Error, "lota fuse writes the app's #{Notices::FILE} from the Lota gem it ships, and #{File.basename(gem)} cannot " \
        "give them: #{e.message}. Fuse with a Lota gem that carries its notices."
    end

    # Where Fledge puts the gem whose full name is +name+ in the app,
    # relative to the folder that holds its +app+ folder: in the runtime's
    # gem folder for this Ruby's ABI, which on Windows is inside the
    # runtime's +ruby+ folder (Fledge's doc/licensing.md, "Your app's own
    # gems").
    private def gem_folder(name)
      folders = ["lib", "ruby", "gems", RbConfig::CONFIG.fetch("ruby_version"), "gems", name]
      folders.unshift("ruby") if lota_platform.include?("mingw")
      folders.join("/")
    end

    # The Ruby program that prints the path of the Bundler RubyGems picks
    # for the Gemfile BUNDLE_GEMFILE names, as the +bundle+ command picks
    # it (Gem.activate_and_load_bin_path, which finds it as Gem.bin_path
    # does).
    BUNDLER_PATH = 'print Gem.bin_path("bundler", "bundle")'

    # This Ruby's Bundler, as the +bundle+ command picks it in the game's
    # folder. RubyGems picks one of the Bundlers it has by the version
    # that BUNDLER_VERSION names, or Bundler's +version+ setting, or the
    # BUNDLED WITH line of the lockfile of BUNDLE_GEMFILE, or else of the
    # first Gemfile in the working directory or a folder above it
    # (Gem::BundlerVersionFinder and Gem::BundlerSettings.gemfile_path,
    # at RubyGems 4.1.0.beta3), and in a program that runs in a bundle, it
    # is that bundle's (Gem.find_spec_for_exe). So it is asked for in a
    # Ruby of its own, in the game's folder, with the environment of the
    # Bundler commands Fuse runs (#environment): the folder and the bundle
    # +lota fuse+ is run from, and the variables they set, never choose it.
    private def bundler
      path = IO.popen(environment(@directory), [RbConfig.ruby, "-e", BUNDLER_PATH], chdir: @directory, err: File::NULL, &:read)
      status = $? #: Process::Status
      return [RbConfig.ruby, path] if status.success? && !path.empty?

      raise Error, "found no Bundler for #{RbConfig.ruby}; install it with gem install bundler."
    end

    # The path of the program +name+ on PATH, with Windows' extensions for
    # a program, or +nil+.
    private def executable(name, windows: Gem.win_platform?)
      extensions = windows ? ENV.fetch("PATHEXT", ".EXE;.BAT;.CMD").split(";") : [""]
      ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |folder|
        extensions.each do |extension|
          candidate = File.join(folder, "#{name}#{extension}")
          return candidate if File.file?(candidate) && File.executable?(candidate)
        end
      end
      nil
    end

    private def write_project(settings, gem, locked)
      identity = identity(settings)
      folder = Fuse.folder_name(identity)
      FileUtils.rm_rf(project)
      cache = File.join(project, "vendor", "cache")
      FileUtils.mkdir_p(cache)
      copy_cache(cache, locked) if locked
      FileUtils.cp(gem, cache)
      copy_game(@directory, File.join(project, GAME_FOLDER, folder))
      write_lockfile if locked
      File.write(File.join(project, "Gemfile"), gemfile(folder, locked))
      write_bundle_config
      File.write(File.join(project, "fledge.kdl"), fledge_kdl(name(settings), identity, folder))
      File.write(File.join(project, "main.rb"), entry_script(folder))
    end

    # Writes the game's lockfile into the project, without a checksum of
    # Lota's, which may be that of the gem developers install.
    private def write_lockfile
      File.write(lockfile, Lockfile.without_checksums(File.read(File.join(@directory, "Gemfile.lock")), "lota"))
    end

    # Gives the project's lockfile +checksum+ for the Lota gem it ships,
    # whose version and platform are +build+, so that Fledge takes the file
    # in the project's <tt>vendor/cache</tt>, which has that checksum, and
    # never one of the same name that a gem server has.
    private def pin_lota(build, checksum)
      File.write(lockfile, Lockfile.with_checksum(File.read(lockfile), "lota", build, checksum))
    end

    # The path of the project's lockfile.
    private def lockfile
      File.join(project, "Gemfile.lock")
    end

    # Writes the project's Bundler settings, in its
    # <tt>.bundle/config</tt>, the level Bundler reads before any other
    # (Bundler::Settings#[] and #configs, at Bundler 4.1.4), from which
    # Fledge takes the groups the app ships beyond the Gemfile's default
    # one (Fledge::Bundle::Groups, at FLEDGE_REF). They are the game's
    # +with+ and +without+, as Bundler reads them for the game's folder
    # (#game_bundler_settings), but a group in +with+ leaves +without+,
    # since Bundler sets up a group both name
    # (Bundler::Definition#requested_groups) and refuses a file that
    # names one in both (Bundler::Settings::Validator).
    private def write_bundle_config
      settings = game_bundler_settings
      with = settings[:with].map(&:to_s)
      without = settings[:without].map(&:to_s) - with
      FileUtils.mkdir_p(File.join(project, ".bundle"))
      File.write(File.join(project, ".bundle", "config"),
        %(---\nBUNDLE_WITHOUT: "#{without.join(':')}"\nBUNDLE_WITH: "#{with.join(':')}"\n))
    end

    # Bundler's settings for the game's folder, as Bundler reads them
    # there: the game's own <tt>.bundle/config</tt>, or the folder
    # BUNDLE_APP_CONFIG names (Bundler.app_config_path), then the
    # environment, then the developer's own settings.
    private def game_bundler_settings
      require "bundler"
      Bundler::Settings.new(Pathname.new(File.expand_path(ENV.fetch("BUNDLE_APP_CONFIG", ".bundle"), @directory)))
    end

    # Copies the game's <tt>vendor/cache</tt> to +cache+, the project's,
    # but for the builds +locked+ locks for platforms other than this one,
    # which Bundler would keep in the project's lockfile without a
    # checksum, and which Fledge refuses (its doc/gems.md, "A gem that
    # only vendor/cache holds"), and but for any gem of Lota's, since the
    # project ships the Lota that fuses it.
    private def copy_cache(cache, locked)
      from = File.join(@directory, "vendor", "cache")
      return unless File.directory?(from)

      others = locked.other_builds(lota_platform)
      Dir.each_child(from) do |child|
        next if others.include?(child) || LOTA_GEM.match?(child)

        FileUtils.cp_r(File.join(from, child), cache, preserve: true)
      end
    end

    # The Bundler commands that lock the project, each as what follows
    # <tt>bundle</tt>. A game's lockfile, which the project starts from,
    # first loses its other platforms, whose builds the project does not
    # hold (#copy_cache), in a command of its own, since Bundler resolves
    # for every platform a lockfile names before it removes any when it is
    # also asked for checksums (Bundler::CLI::Lock#run); then it gains
    # +platform+, in the form Lota's gem names it, which Fledge's runtime
    # takes.
    private def lock_commands(locked, platform)
      return [%w[lock --add-checksums]] unless locked

      others = locked.other_platforms(platform)
      [*(others.empty? ? [] : [["lock", "--remove-platform", *others]]), ["lock", "--add-platform", platform, "--add-checksums"]]
    end

    # The game's identity: its <tt>t.identity</tt>, or the name
    # the +lota+ program gives a game that sets none (Boot.folder_identity).
    private def identity(settings)
      Fuse.identity(settings, @directory)
    end

    # The app's name: the window's title, or the game's, or, when conf.rb
    # leaves the title LÖVE's default, the game folder's name.
    private def name(settings)
      Fuse.app_name(settings, File.basename(@directory))
    end

    # The identity of a game at +path+, a folder or a game in one file,
    # whose conf.rb leaves +settings+: its <tt>t.identity</tt>, or else the
    # name the +lota+ program gives a game at +path+ that sets none
    # (Boot.folder_identity).
    #
    # === Example
    #
    #   Lota::Fuse.identity(Lota::Settings.new, "games/Sample Game.lota") # => "Sample Game"
    def self.identity(settings, path)
      identity = settings.identity
      identity = identity.to_s if identity.is_a?(Symbol)
      return identity if identity.is_a?(String) && !identity.strip.empty?

      Boot.folder_identity(path)
    end

    # The name of the app of a game whose conf.rb leaves +settings+: the
    # window's title, or the game's, or +fallback+ when conf.rb leaves the
    # title LÖVE's default.
    #
    # === Example
    #
    #   Lota::Fuse.app_name(Lota::Settings.new, "sample_game") # => "sample_game"
    def self.app_name(settings, fallback)
      window = settings.window
      title = window.title if window.is_a?(Settings::Window)
      title = (title || settings.title).to_s.strip
      (title.empty? || title == UNTITLED) ? fallback : title
    end

    # Copies the game's files, but not the folders of LEFT_OUT, the paths
    # that Options#exclude matches, or the folder this build writes to,
    # should it be inside the game's folder.
    private def copy_game(from, to)
      FileUtils.mkdir_p(to)
      Dir.each_child(from) do |child|
        source = File.join(from, child)
        next if source == out || LEFT_OUT.any? { |name| source == File.join(@directory, name) }
        next if excluded?(source)

        target = File.join(to, child)
        if File.directory?(source)
          copy_game(source, target)
        else
          FileUtils.cp(source, target, preserve: true)
        end
      end
    end

    # Whether Options#exclude leaves out the path +source+ in the game,
    # noting it and the patterns that matched it.
    private def excluded?(source)
      relative = source.delete_prefix("#{@directory}/")
      directory = File.directory?(source)
      hits = @options.exclude.select { |pattern| excludes?(pattern, relative, directory:) }
      return false if hits.empty?

      @matched.concat(hits)
      @left_out << relative
      true
    end

    # The project's Gemfile: the game's, evaluated where the game's copy
    # is, so that its paths are read from there, or else a source of
    # gems; then Lota, unless the game's asks for it.
    private def gemfile(folder, locked)
      game = locked ? "eval_gemfile #{"#{GAME_FOLDER}/#{folder}/Gemfile".inspect}" : 'source "https://rubygems.org"'
      lines = ["# frozen_string_literal: true", "", "# Written by lota fuse, which writes it again on every build.", game]
      lines.push("", %(gem "lota", "#{VERSION}")) unless locked&.depends_on?("lota")
      "#{lines.join("\n")}\n"
    end

    private def fledge_kdl(name, identity, folder)
      Node.document("Written by lota fuse, which writes it again on every build.", fledge_nodes(name, identity, folder))
    end

    # The nodes of the project's <tt>fledge.kdl</tt>, for the app named
    # +name+ of the game whose identity is +identity+, which is copied into
    # the folder +folder+ of GAME_FOLDER.
    private def fledge_nodes(name, identity, folder)
      Fuse.fledge_nodes(name, @options.identifier || Fuse.placeholder_identifier(identity), folder,
        version: @options.app_version, icon: @options.icon)
    end

    # The nodes <tt>fledge.kdl</tt> has for every game, for the app named
    # +name+, known by +identifier+, whose game is in the folder +folder+
    # of GAME_FOLDER, with its +version+ and its +icon+, a path in the
    # game's folder without its extension, when it has them. Fledge leaves out of an app what git ignores in the
    # project's folder, by the <tt>.gitignore</tt> files in it or those of
    # a repository around it, and a game's own may ignore what a tool
    # builds for it, such as its assets. The app holds the game as its
    # folder is, so <tt>ship-ignored</tt> lists the game, and the notices.
    #
    # === Example
    #
    #   puts Lota::Fuse.fledge_nodes("Sample Game", "com.example.SampleGame", "SampleGame")
    #   # name "Sample Game"
    #   # kind "windowed"
    #   # identifier "com.example.SampleGame"
    #   # ship-ignored "game/SampleGame" "NOTICES.txt"
    def self.fledge_nodes(name, identifier, folder, version: nil, icon: nil)
      [
        Node.build("name", name),
        Node.build("kind", "windowed"),
        Node.build("identifier", identifier),
        Node.build("ship-ignored", "#{GAME_FOLDER}/#{folder}", Notices::FILE),
        *(version ? [Node.build("version", version)] : []),
        *(icon ? [Node.build("icon", File.join(GAME_FOLDER, folder, icon))] : []),
      ]
    end

    # The project's entry script, for the game in the folder +folder+ of
    # GAME_FOLDER (Fuse.entry_script).
    private def entry_script(folder)
      Fuse.entry_script(folder)
    end

    # The entry script of a project whose game is in the folder +folder+
    # of GAME_FOLDER: it turns YJIT on where the runtime has it and starts
    # the game fused, again each time it restarts.
    #
    # === Example
    #
    #   Lota::Fuse.entry_script("Sample Game").lines.last
    #   # => "exit Lota::Boot.new(File.join(__dir__, \"game\", \"Sample Game\"), ARGV, fused: true).call\n"
    def self.entry_script(folder)
      <<~RUBY
        # frozen_string_literal: true

        # Written by lota fuse, which writes it again on every build. Starts
        # the game in #{GAME_FOLDER}/#{folder} as a fused game, as a shipped game starts,
        # which starts again in this process when it restarts
        # (Lota::Boot#call).
        RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
        require "lota"
        exit Lota::Boot.new(File.join(__dir__, #{GAME_FOLDER.inspect}, #{folder.inspect}), ARGV, fused: true).call
      RUBY
    end

    # Runs +arguments+ after the Bundler command in +folder+, with an
    # environment that names the Gemfile there, has +settings+, and has none
    # of the bundle this program may run in. Raises Error, naming +step+
    # and saying +why+ it may have failed, if it fails.
    private def run(bundle, *arguments, folder:, step:, why:, settings: {})
      return if system(environment(folder).merge(settings), *bundle, *arguments, chdir: folder)

      raise Error, "#{step} failed (bundle #{arguments.join(' ')} in #{folder}). #{why}"
    end

    # Runs <tt>fledge build</tt> in +folder+, the project's or a copy of
    # it, from Fledge's own Gemfile, with that Gemfile's Bundler +settings+
    # and the signing options of Options that are given, as Fledge's own
    # options of the same names, printing each path it reports, and returns
    # them. Fledge reads FLEDGE_SIGN_COMMAND from the environment, which it
    # runs in as this program does. Raises Error, saying +why+ it may have
    # failed, if one is given, when it fails.
    private def build(bundle, folder, settings, why: nil)
      command = [*bundle, "exec", "fledge", "build", "--out", out, *Signing.of(@options).arguments]
      reader, writer = IO.pipe
      pid = spawn(environment(tools).merge(settings), *command, chdir: folder, out: writer)
      writer.close
      paths = reader.each_line.map do |line|
        $stdout.puts line
        line.chomp
      end
      reader.close
      _, status = Process.wait2(pid)
      raise Error, ["fledge build failed (exit status #{status.exitstatus}).", why].compact.join(" ") unless status.success?

      paths
    end

    # The environment of a Bundler command for the Gemfile in +folder+:
    # none of Bundler's settings from the environment, which Fledge would
    # read for the game's bundle as well as for its own, and none of the
    # bundle this program may run in, whose setup <tt>bundle exec</tt>
    # names in RUBYOPT by its full path.
    private def environment(folder)
      env = ENV.keys.grep(/\ABUNDLER?_/).to_h { |key| [key, nil] } #: Hash[String, String?]
      rubyopt = ENV["RUBYOPT"].to_s.gsub(%r{-r\s*\S*bundler/setup\S*}, "").squeeze(" ").strip
      env.merge("BUNDLE_GEMFILE" => File.join(folder, "Gemfile"), "RUBYOPT" => rubyopt.empty? ? nil : rubyopt)
    end
  end
end
