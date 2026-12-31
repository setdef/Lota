# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "rbconfig"
require "rubygems/package"
require "tmpdir"
require_relative "fuse/fledge"
require_relative "fuse/game_gems"
require_relative "fuse/lockfile"
require_relative "fuse/node"
require_relative "notices"

module Lota
  # What every app of Lota's is built from, and what builds the apps that are
  # Lota's own: the fuser, Lota's app, and the gem that developers install
  # (doc/contributors/design/packaging.md, "The apps that Lota builds").
  #
  # A player of a Lota game has no Ruby, no Lota, and no LÖVE. Fledge
  # (github.com/setdef/Fledge) packages a Ruby program with a Ruby of its
  # own, but it builds a project, with a Gemfile, a lockfile, and an entry
  # script, and a game folder is none of those.
  #
  # Fuse's own methods say what such a project has for a game: the app's
  # name, its identifier, the folder named for the game's identity, so that
  # it saves where LÖVE's fused game saves
  # (doc/contributors/design/game.md), the nodes of <tt>fledge.kdl</tt>, and
  # an entry script that turns YJIT on where the runtime has it and boots
  # the game fused. Lota::Fuser writes the project of a person's game with
  # them.
  #
  # An instance builds an app that ships Lota and no gem beside it, from a
  # folder that Lota's own tasks write, with its conf.rb and main.rb. It
  # writes the project, with a Gemfile that pins Lota to this version and
  # the Lota gem in <tt>vendor/cache</tt>, has Bundler lock it, writes the
  # app's notices (Lota::Notices) from that very gem, so that they name
  # what this platform's app has in it, and runs <tt>fledge build</tt>.
  # Fledge builds for the computer it runs on, so each platform's app is
  # built on that platform.
  #
  # Fledge is a gem that holds a whole app, its Ruby included. It runs from
  # a Gemfile of its own, beside the project (Fuse::Fledge), so it is none
  # of the gems that the app ships.
  #
  # === Example
  #
  #   Lota::Fuse.new("dist/player/app", out: "dist/player", identifier: "org.setdef.lota", app_version: "1.0.0").call
  #   # => ["/home/me/dist/player/Lota-x86_64-linux.tar.gz", ...]
  class Fuse
    # The error Fuse raises when it cannot build, with a message for the
    # person who ran it.
    class Error < StandardError; end

    # The tag of the release of Fledge that Lota's tools build with. Its
    # runtimes contain the Ruby Lota's gems are built on, from
    # outfit-rb/builds (doc/contributors/design/packaging.md, "The
    # runtime"), so this moves with the release of outfit-rb/builds in
    # <tt>mise.toml</tt> and with Fledge::LOCKFILE
    # (doc/contributors/development.md, "Moving Ruby's pin").
    FLEDGE_REF = "v0.37.2"

    # The first parts of the placeholder identifier given to a game whose
    # developer gives none: example.com is reserved for examples
    # (RFC 2606), so it names no one's app.
    IDENTIFIER_PREFIX = "com.example"

    # The platforms Lota publishes a precompiled gem for.
    PLATFORMS = %w[arm64-darwin x86_64-linux-gnu aarch64-linux-gnu x64-mingw-ucrt aarch64-mingw-ucrt].freeze

    # The folder, in the project and so in the app, that holds the folder
    # named for the game's identity, so that no identity meets a name the
    # project's own files or Fledge's take.
    GAME_FOLDER = "game"

    # The folder in #out that holds the project Fuse writes.
    PROJECT_FOLDER = "fuse-project"

    # The folder in #out that holds the Gemfile Fledge runs from,
    # beside the project rather than in it, since everything in the
    # project goes into the app.
    TOOLS_FOLDER = "fuse-tools"

    # The name LÖVE gives a game whose conf sets no title, which the app is
    # not given: it takes the name of the game's file instead.
    UNTITLED = "Untitled"

    # Characters no folder name may hold on Windows, macOS, or Linux.
    UNSAFE = %r{[\x00-\x1f<>:"/\\|?*]}

    # Names Windows reserves for devices, which no folder may take.
    RESERVED = /\A(con|prn|aux|nul|com\d|lpt\d)(\..*)?\z/i

    # The folders of a game that its app leaves out, as Fledge leaves them
    # out of a project it builds (its README, Usage): its Git repository
    # and Bundler's, which hold no game.
    LEFT_OUT = %w[.git .bundle vendor/bundle vendor/cache].freeze

    # Prepares to build the app whose conf.rb and main.rb are in the folder
    # +path+.
    #
    # [path] String path of the folder that stands in for a game.
    # [out] String folder, relative to the working directory, where Fledge
    #   writes the app and Fuse writes the project it builds from.
    # [identifier] String reverse-DNS name the system knows the app by.
    # [app_version] String version of the app.
    # [platform] The String RubyGems platform to build for, which is this
    #   computer's (Fuse.this_platform), since Fledge builds for the
    #   computer it runs on.
    # [gem_file] String path of the Lota gem to ship, or +nil+ for the one
    #   RubyGems installed for this platform (Fuse.installed_gem).
    # [bundle] The command that runs Bundler, as an Array of Strings: by
    #   default this Ruby's (#bundler).
    def initialize(path, out:, identifier:, app_version:, platform: Fuse.this_platform, gem_file: nil, bundle: nil)
      @directory = File.expand_path(path)
      @out = File.expand_path(out)
      @identifier = identifier
      @app_version = app_version
      @platform = platform
      @gem_file = gem_file
      @bundle = bundle
    end

    # The folder Fledge writes the app to, as an absolute path.
    attr_reader :out

    # Writes the project and builds it with <tt>fledge build</tt>,
    # printing each path Fledge reports as it reports it, and returns
    # them. Raises Error when this computer, or a step of the build, stands
    # in the way, saying which.
    def call
      lota_platform
      gem = @gem_file || Fuse.installed_gem(@platform)
      bundle = @bundle || bundler
      fledge = Fledge.new(tools)
      write_project(BootSequence.new(@directory).read_settings, gem)
      fledge.write
      run(bundle, "lock", "--add-checksums", folder: project, step: "Locking the project's gems", why: LOCKING)
      pin_lota(gem)
      warn fledge.announcement
      run(bundle, "install", folder: tools, step: "Installing Fledge", why: fledge.advice, settings: fledge.settings)
      write_notices(File.join(project, "vendor", "cache", File.basename(gem)))
      build(bundle, project, fledge.settings)
    end

    # What Fuse says when Bundler cannot lock the project: Bundler says
    # why, and it reads each gem's checksum from the gem servers the
    # Gemfile names (Bundler::Definition#add_checksums).
    LOCKING = "Bundler says above why. It asks the gem servers the Gemfile names for each gem's checksum, which needs " \
      "the network."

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
        "(gem install --local lota-#{VERSION}-PLATFORM.gem)."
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

    # The number of the release of Fledge that FLEDGE_REF names, as
    # RubyGems.org has it.
    def self.fledge_version
      FLEDGE_REF.delete_prefix("v")
    end

    # The platform of PLATFORMS this computer is. Raises Error when Lota has
    # no gem for it.
    private def lota_platform
      name = Fuse.platform_name(@platform)
      return name if name

      raise Error, "Lota has no gem for #{@platform}, so it can't build an app here. " \
        "It builds on #{PLATFORMS.join(', ')}."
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
      Dir.mktmpdir("lota-notices-") do |dir|
        package = Gem::Package.new(gem)
        package.extract_files(dir, Notices::MANIFEST)
        package.extract_files(dir, "#{Notices::LICENSES}/*")
        notices = Notices.read(dir, platform: lota_platform, gem_folder: gem_folder(File.basename(gem, ".gem")))
        File.write(File.join(project, Notices::FILE), notices.text)
      end
    rescue Notices::Error => e
      raise Error, "the app's #{Notices::FILE} comes from the Lota gem it ships, and #{File.basename(gem)} can't give it: " \
        "#{e.message}. Build with a library gem that has its notices."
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

    # This Ruby's Bundler, as the +bundle+ command picks it in the app's
    # folder. RubyGems picks one of the Bundlers it has by the version
    # that BUNDLER_VERSION names, or Bundler's +version+ setting, or the
    # BUNDLED WITH line of the lockfile of BUNDLE_GEMFILE, or else of the
    # first Gemfile in the working directory or a folder above it
    # (Gem::BundlerVersionFinder and Gem::BundlerSettings.gemfile_path,
    # at RubyGems 4.1.0.beta3), and in a program that runs in a bundle, as
    # Rake does, it is that bundle's (Gem.find_spec_for_exe). So it is asked
    # for in a Ruby of its own, in the app's folder, with the environment of
    # the Bundler commands Fuse runs (Fuse.environment): the folder and the
    # bundle Fuse is run from, and the variables they set, never choose it.
    private def bundler
      path = IO.popen(Fuse.environment(@directory), [RbConfig.ruby, "-e", BUNDLER_PATH], chdir: @directory, err: File::NULL, &:read)
      status = $? #: Process::Status
      return [RbConfig.ruby, path] if status.success? && !path.empty?

      raise Error, "found no Bundler for #{RbConfig.ruby}; install it with gem install bundler."
    end

    private def write_project(settings, gem)
      identity = Fuse.identity(settings, @directory)
      folder = Fuse.folder_name(identity)
      FileUtils.rm_rf(project)
      FileUtils.mkdir_p([File.join(project, "vendor", "cache"), File.join(project, GAME_FOLDER)])
      FileUtils.cp(gem, File.join(project, "vendor", "cache"))
      FileUtils.cp_r(@directory, File.join(project, GAME_FOLDER, folder), preserve: true)
      File.write(File.join(project, "Gemfile"), GEMFILE)
      nodes = fledge_nodes(Fuse.app_name(settings, File.basename(@directory)), folder)
      File.write(File.join(project, "fledge.kdl"), Node.document(WRITTEN, nodes))
      File.write(File.join(project, "main.rb"), entry_script(folder))
    end

    # What each file that Fuse writes says of itself, since the next build
    # writes it again.
    WRITTEN = "Written by Lota's tools, which write it again on every build."

    # The project's Gemfile, which asks for Lota alone. The fuser gives the
    # one of its own project to each app it makes of a game with no gems.
    GEMFILE = <<~RUBY
      # frozen_string_literal: true

      # #{WRITTEN}
      source "https://rubygems.org"

      gem "lota", "#{VERSION}"
    RUBY

    # Pins the project's lockfile to +gem+, the path of the Lota gem that it
    # ships (GameGems.pin).
    private def pin_lota(gem)
      GameGems.pin(project, gem)
    end

    # The identity of a game at +path+, a folder or a game in one file,
    # whose conf.rb leaves +settings+: its <tt>t.identity</tt>, or else the
    # name the +lota+ program gives a game at +path+ that sets none
    # (BootSequence.folder_identity).
    #
    # === Example
    #
    #   Lota::Fuse.identity(Lota::Settings.new, "games/Sample Game.lota") # => "Sample Game"
    def self.identity(settings, path)
      identity = settings.identity
      identity = identity.to_s if identity.is_a?(Symbol)
      return identity if identity.is_a?(String) && !identity.strip.empty?

      BootSequence.folder_identity(path)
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

    # The nodes of the project's <tt>fledge.kdl</tt>, for the app named
    # +name+ whose folder in GAME_FOLDER is +folder+.
    private def fledge_nodes(name, folder)
      Fuse.fledge_nodes(name, @identifier, folder, version: @app_version)
    end

    # The nodes <tt>fledge.kdl</tt> has for every game, for the app named
    # +name+, known by +identifier+, whose game is in the folder +folder+
    # of GAME_FOLDER, with its +version+ and its +icon+, a path in the
    # game's folder without its extension, when it has them. Fledge
    # leaves out of an app what git ignores in the project's folder, by the
    # <tt>.gitignore</tt> files in it or those of a repository around it,
    # and a game's own may ignore what a tool builds for it, such as its
    # assets. The app holds the game as its folder is, so
    # <tt>ship-ignored</tt> lists the game, and the notices.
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

        # Written by Lota's tools. Starts the game in #{GAME_FOLDER}/#{folder} fused, as a
        # shipped game starts, which starts again in this process when it
        # restarts (Lota::Boot#call).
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
      return if system(Fuse.environment(folder).merge(settings), *bundle, *arguments, chdir: folder)

      raise Error, "#{step} failed (bundle #{arguments.join(' ')} in #{folder}). #{why}"
    end

    # Runs <tt>fledge build</tt> in +folder+, the project's, from Fledge's
    # own Gemfile, with that Gemfile's Bundler +settings+, printing each path
    # it reports, and returns them. Raises Error when it fails.
    private def build(bundle, folder, settings)
      command = [*bundle, "exec", "fledge", "build", "--out", out]
      reader, writer = IO.pipe
      pid = spawn(Fuse.environment(tools).merge(settings), *command, chdir: folder, out: writer)
      writer.close
      paths = reader.each_line.map do |line|
        $stdout.puts line
        line.chomp
      end
      reader.close
      _, status = Process.wait2(pid)
      raise Error, "fledge build failed (exit status #{status.exitstatus})." unless status.success?

      paths
    end

    # The environment of a Bundler command for the Gemfile in +folder+:
    # none of Bundler's settings from the environment, which Fledge would
    # read for the game's bundle as well as for its own, and none of the
    # bundle this program may run in, whose setup <tt>bundle exec</tt>
    # names in RUBYOPT by its full path.
    def self.environment(folder)
      env = ENV.keys.grep(/\ABUNDLER?_/).to_h { |key| [key, nil] } #: Hash[String, String?]
      rubyopt = ENV["RUBYOPT"].to_s.gsub(%r{-r\s*\S*bundler/setup\S*}, "").squeeze(" ").strip
      env.merge("BUNDLE_GEMFILE" => File.join(folder, "Gemfile"), "RUBYOPT" => rubyopt.empty? ? nil : rubyopt)
    end
  end
  private_constant :Fuse
end
