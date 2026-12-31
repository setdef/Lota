# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "open3"
require "rbconfig"
require "digest"
require "rubygems/package"
require "tmpdir"
require_relative "gem_command"
require_relative "native_format"

# Checks that each gem works once packaged, not just in the repository.
#
# The repository hides packaging mistakes. A file the gemspec forgets still
# loads from the working tree, and a bundle whose rpaths point into vendor/
# still finds its frameworks there, so the gem works in development and
# breaks once installed. This check builds each gem, then proves the
# package on its own: its files, its signatures, and scripts that load it
# in fresh processes that cannot see the repository.
#
# Each gem comes twice. The source gem cannot build once installed, since
# it ships no LÖVE sources, so the check installs it and expects gem
# install to stop with the message that names the precompiled gem. The
# precompiled gem (NativeGem) carries the compiled bundle and the
# libraries it loads, frameworks on macOS, and the REUSE record of who
# wrote them under which licenses. What a binary loads, and how a run
# reports what it loaded, are its platform's (NativeFormat).
#
# Fast mode unpacks the precompiled gem, checks its licensing with the
# REUSE tool, and loads it from there. Delivery
# takes a precompiled gem already built, by rake package:native here or by
# CI's gate job on another runner, installs it into an empty GEM_HOME that
# sees no other installed gem, then runs the lota executable RubyGems
# wrote: lota --version, and lota on each of the target's games, with
# Lota loaded only from the installed gem.
#
# gem build and Gem::Package.build still build a gemspec they warn about,
# such as one with no homepage, so every check fails on a warning either
# prints.
class PackageCheck
  # One gem to check.
  #
  # [name] Gem name.
  # [dir] Directory holding the gemspec, relative to the repository.
  # [packaged] Paths the source gem ships, relative to +dir+; anything else
  #   in the package is a development file that leaked in.
  # [native_packaged] Paths only the precompiled gem adds outside
  #   +packaged+.
  # [extension] Path of the compiled extension inside the gem, without its
  #   file extension.
  # [native] The NativeGem that builds the precompiled gem.
  # [refusal] Text the source gem's gem install stops with.
  # [smoke] Ruby source that exercises the gem. ARGV[0] is the gem's
  #   directory.
  # [games] The Games that delivery runs with the lota program.
  class Target < Data.define(:name, :dir, :packaged, :native_packaged, :extension, :native, :refusal, :smoke, :games)
    # The gemspec file name.
    def gemspec
      "#{name}.gemspec"
    end

    # Path of the compiled extension inside the gem.
    def extension_file
      "#{extension}.#{RbConfig::CONFIG['DLEXT']}"
    end
  end

  # A game for the lota program.
  #
  # [name] What the check calls it.
  # [folder] The game's folder, relative to the repository, or nil for one
  #   the check writes from +files+.
  # [files] Each file's name to its source, when +folder+ is nil.
  # [gems] The gems the game requires besides Lota, which the check copies
  #   beside it from where this machine has them installed, with what they
  #   depend on.
  # [arguments] What the lota program passes the game.
  # [output] What the game prints, matched against everything but what
  #   the run reports of the libraries it loaded: a Regexp, or something
  #   that, called with what each game before it printed, by name, returns
  #   the Regexp, for a game whose output depends on what an earlier one
  #   found out about the machine.
  # [status] The exit status it ends with.
  # [background] Whether its window stays in the background (BACKGROUND),
  #   as every game the check runs does unless it needs keyboard focus.
  class Game < Data.define(:name, :folder, :files, :gems, :arguments, :output, :status, :background)
    def initialize(background: true, **)
      super
    end

    # The Regexp what the game prints must match, given what each game
    # before it +printed+, by name.
    def expected(printed)
      output.respond_to?(:call) ? output.call(printed) : output
    end
  end

  # SDL's hints that keep a program's windows from activating it, so a
  # check's run takes no keyboard focus from the person at the computer
  # (test/test_helper.rb says how each works). They go to the runs alone,
  # never into what a player's game does.
  BACKGROUND = {
    "SDL_MAC_BACKGROUND_APP" => "1",
    "SDL_WINDOW_ACTIVATE_WHEN_SHOWN" => "0",
    "SDL_WINDOW_ACTIVATE_WHEN_RAISED" => "0",
  }.freeze

  # OpenAL Soft's settings for a check's runs (tasks/alsoft.conf): every
  # Source plays through its null backend, which opens a device that plays
  # nothing, so a run makes no sound and needs no audio device, as on a CI
  # runner, while the gem's OpenAL Soft still loads and opens; and its
  # mixer asks for no real-time priority, which on a Linux without RTKit
  # it reports as an error, so a run prints only what its game prints. It
  # goes to the runs alone.
  SILENT = { "ALSOFT_CONF" => File.expand_path("alsoft.conf", __dir__) }.freeze

  # Raised when a check fails; the message says what to fix.
  class Failure < StandardError; end

  # How RubyGems starts each warning it prints (Gem::StreamUI#alert_warning).
  WARNING = /^WARNING: /

  # How the lota program's guard (#guard) reports where Lota loaded from.
  LOADED_FROM = /^lota-package-check: lota loaded from (.+)$/

  # Unsets what Bundler and the repository put in a child's environment.
  UNBUNDLED = %w[BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLER_SETUP BUNDLER_VERSION RUBYOPT RUBYLIB]
    .to_h { |name| [name, nil] }.freeze

  # Loads every Ruby file the package ships, so a require between packaged
  # files that names a file the package lacks fails here. The files of
  # lota/rubocop are left out, since they need RuboCop, which a game adds
  # to its own Gemfile as it adds Fiddle, and which the package does not
  # depend on. Each is required by its name, as a program that uses the gem
  # requires it, so it loads from the load path's one spelling of the
  # package's folder. Ruby takes two spellings of one file for two files and
  # loads it twice, and the folder's path here can be spelled another way:
  # Dir.glob on Windows expands a short name, such as RUNNER~1, which
  # GEM_HOME and so the load path keep.
  REQUIRE_ALL = <<~RUBY
    Dir.glob("**/*.rb", base: File.join(ARGV.fetch(0), "lib")).sort.each do |file|
      next if file.end_with?("/version.rb") || file.start_with?("lota/rubocop")

      require file.delete_suffix(".rb")
    end
  RUBY

  # Fails when a smoke script loaded anything from the repository instead
  # of the package. ARGV[1] is the repository root.
  ISOLATED = <<~'RUBY'
    roots = [ARGV.fetch(1), File.realpath(ARGV.fetch(1))].map { |root| "#{root}/" }
    leaked = $LOADED_FEATURES.select { |feature| feature.start_with?(*roots) }
    abort "loaded from the repository instead of the package: #{leaked.join(", ")}" if leaked.any?
  RUBY

  # [root] The repository root.
  # [gems] The gems to check, in dependency order.
  # [out] Where progress goes.
  # [format] The NativeFormat of the platform the gems are for.
  # [commands] What runs the programs the check runs, as Open3 does.
  def initialize(root:, gems:, out: $stdout, format: NativeFormat.host, commands: Open3)
    @commands = commands
    @root = root
    @gems = gems
    @out = out
    @format = format
  end

  # Checks that each source gem stops at install, then builds, unpacks,
  # and smoke-tests each precompiled gem.
  def fast
    Dir.mktmpdir("lota-package") do |work|
      work = File.realpath(work)
      @gems.each { |gem| refuse_source(gem, work) }
      unpacked = @gems.to_h { |gem| [gem, unpack(build_native(gem, work), work)] }
      unpacked.each { |gem, dir| verify_native(gem, dir) }
      smoke(env: isolated_env(File.join(work, "gems")), load_paths: unpacked.values.map { |dir| File.join(dir, "lib") },
        gem_dirs: unpacked)
    end
  end

  # Installs each precompiled gem, from the .gem +files+ already built,
  # into an empty GEM_HOME, then runs its executable and its smoke script
  # from there. Each package is checked for missing and development files
  # first, as a build here is.
  def deliver(files)
    packages = precompiled(files)
    Dir.mktmpdir("lota-package") do |work|
      work = File.realpath(work)
      home = File.join(work, "gems")
      env = isolated_env(home)
      @gems.each do |gem|
        verify_files(gem, unpack(packages.fetch(gem), work), gem.packaged + gem.native_packaged,
          assembled: gem.native.assembled)
        install(gem, packages.fetch(gem), env, work)
      end
      installed = @gems.to_h { |gem| [gem, Dir.glob(File.join(home, "gems", "#{gem.name}-*")).first] }
      installed.each do |gem, dir|
        verify_native(gem, dir, where: "installed")
        verify_sources(gem, dir)
        run_executable(gem, home, env, work)
      end
      smoke(env:, load_paths: [], gem_dirs: installed)
    end
  end

  # The warnings in what RubyGems printed while building a gem, one line
  # each.
  def self.warnings(output)
    output.lines.grep(WARNING).map(&:chomp)
  end

  # How Minitest ends its report: how many tests ran, asserted, failed,
  # raised, and skipped.
  SUMMARY = /^\d+ runs, \d+ assertions, \d+ failures, \d+ errors, \d+ skips$/

  # The summary of the tests a game ran, from what it +printed+, or nil
  # for a game that ran none.
  def self.summary(printed)
    printed[SUMMARY]
  end

  # Copies the installed gem +spec+ describes into the GEM_HOME +home+: its
  # files, its specification, and the extensions built for it.
  def self.copy_gem(spec, home)
    [spec.full_gem_path, spec.loaded_from, spec.extension_dir].each do |path|
      next unless File.exist?(path)

      copy = File.join(home, path.delete_prefix("#{spec.base_dir}/"))
      FileUtils.mkdir_p(File.dirname(copy))
      FileUtils.cp_r(path, copy)
    end
  end

  # Packaged paths that fall outside +allowed+.
  def self.unexpected_files(allowed, contents)
    contents.reject do |path|
      allowed.any? { |prefix| path == prefix || path.start_with?("#{prefix.chomp('/')}/") }
    end
  end

  # Working-tree files that the package lacks.
  def self.missing_files(working_tree, contents)
    working_tree - contents
  end

  # A script the lota program loads first (ruby -r), which, as the game exits,
  # prints where lota.rb loaded from, and what +format+ reports of the
  # libraries the run loaded, and fails the run if anything loaded from
  # +root+'s lib/, where rake compile also puts the bundle. A game in the
  # repository loads its own files from there, so the rest of the
  # repository may load.
  def self.guard(root, format: NativeFormat.host)
    libs = [root, File.realpath(root)].uniq.map { |dir| File.join(dir, "lib", "") }
    <<~RUBY
      at_exit do
        lota = $LOADED_FEATURES.find { |feature| feature.end_with?("/lota.rb") }
        puts "lota-package-check: lota loaded from \#{lota || "nowhere"}"
        #{format.report_libraries.gsub("\n", "\n  ").rstrip}
        leaked = $LOADED_FEATURES.select { |feature| feature.start_with?(*#{libs.inspect}) }
        abort "lota loaded files from the repository's lib/: \#{leaked.join(", ")}" if leaked.any?
      end
    RUBY
  end

  # What the lota program's +output+ shows loaded from outside the GEM_HOME
  # +home+: Lota itself, as the guard reports it, and each library the run
  # loaded that is not the system's own, the bundle among them, as
  # +format+ reads the run's report of them. A run that loaded no such
  # library, or no bundle, is reported too.
  def self.outside(output, home, format: NativeFormat.host)
    installed = File.join(File.realpath(home), "")
    lota = output[LOADED_FROM, 1] || "nowhere the guard reported"
    ours = format.ours(output)
    native = ours.grep(%r{/lota/native\.(?:bundle|so)\z})
    problems = (["Lota from #{lota}"] if !lota.start_with?(installed)).to_a
    problems << "no library of LÖVE's at all" if (ours - native).empty?
    problems << "no lota/native bundle at all" if native.empty?
    problems + ((ours - native) + native).reject { |path| path.start_with?(installed) }
  end

  private def build(gem, work)
    output = File.join(work, "#{gem.name}.gem")
    printed = run!(UNBUNDLED, *GemCommand.command, "build", gem.gemspec, "--output", output,
      chdir: File.join(@root, gem.dir))
    warnings = self.class.warnings(printed)
    raise Failure, "gem build #{gem.gemspec} warned:\n#{warnings.join("\n")}" if warnings.any?

    output
  end

  # Each gem's package in +files+, which must hold a precompiled gem for
  # every gem and nothing else.
  private def precompiled(files)
    specs = files.to_h { |file| [File.expand_path(file), spec_of(file)] }
    unknown = specs.reject { |_, spec| @gems.any? { |gem| gem.name == spec.name } }.keys
    raise Failure, "not gems this repository publishes:\n#{list(unknown)}" if unknown.any?

    @gems.to_h do |gem|
      file, spec = specs.find { |_, given| given.name == gem.name }
      raise Failure, "no precompiled gem given for #{gem.name}" unless file
      raise Failure, "#{File.basename(file)} is #{gem.name}'s source gem; give its precompiled gem" if
        spec.platform == Gem::Platform::RUBY

      [gem, file]
    end
  end

  private def spec_of(file)
    Gem::Package.new(file).spec
  rescue Gem::Package::Error => e
    raise Failure, "#{file} is not a gem: #{e.message}"
  end

  private def build_native(gem, work)
    package = gem.native.build(File.join(work, "native", gem.name))
    unpacked = unpack(package, work)
    verify_files(gem, unpacked, gem.packaged + gem.native_packaged, assembled: gem.native.assembled)
    verify_licensing(gem, unpacked)
    verify_sources(gem, unpacked)
    package
  end

  # Installs the source gem into an empty GEM_HOME, which has to stop
  # with +refusal+ before it compiles anything.
  private def refuse_source(gem, work)
    package = build(gem, work)
    verify_files(gem, unpack(package, work), gem.packaged)
    env = isolated_env(File.join(work, "source-gems"))
    output, status = @commands.capture2e(env, *GemCommand.command, "install", "--norc", "--local", "--no-document",
      "--install-dir", env.fetch("GEM_HOME"), package, chdir: work)
    raise Failure, "#{gem.name}'s source gem installed; it ships no LÖVE sources to build from" if status.success?
    raise Failure, "#{gem.name}'s source gem did not stop with its message:\n#{output}" unless
      output.include?(gem.refusal)

    @out.puts "✅ #{gem.name} (source): gem install stops, naming the precompiled gem"
  end

  private def install(gem, package, env, work)
    @out.puts "Installing #{File.basename(package)} into an empty GEM_HOME..."
    run!(env, *GemCommand.command, "install", "--norc", "--local", "--no-document", "--install-dir",
      env.fetch("GEM_HOME"), package, chdir: work)
    @out.puts "✅ #{gem.name}: installed #{File.basename(package)}"
  end

  private def unpack(package, work)
    dir = File.join(work, "unpacked", File.basename(package, ".gem"))
    Gem::Package.new(package).extract_files(dir)
    dir
  end

  private def contents(dir)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).reject { |path| File.directory?(File.join(dir, path)) }
  end

  # Fails when the package at +dir+ ships a path outside +allowed+, or
  # lacks a file of the working tree's, except under +assembled+, which
  # the package builds for itself.
  private def verify_files(gem, dir, allowed, assembled: [])
    packaged = contents(dir)
    unexpected = self.class.unexpected_files(allowed, packaged)
    tree = working_tree(gem).reject { |path| assembled.any? { |prefix| path.start_with?("#{prefix}/") } }
    missing = self.class.missing_files(tree, packaged)
    problems = []
    problems << "ships development files:\n#{list(unexpected)}" if unexpected.any?
    problems << "lacks files the repository loads (git add them, or add them to spec.files):\n#{list(missing)}" if missing.any?
    raise Failure, "#{File.basename(dir)} #{problems.join("\n")}" if problems.any?

    @out.puts "✅ #{File.basename(dir)}: #{packaged.size} files, none missing, no development files"
  end

  # Tracked and untracked (not ignored) files under the packaged paths. An
  # untracked file is the usual way to lose one: it loads from the working
  # tree, but spec.files comes from git ls-files.
  private def working_tree(gem)
    dir = File.join(@root, gem.dir)
    listed, status = @commands.capture2("git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--",
      *gem.packaged, chdir: dir)
    raise Failure, "git ls-files failed in #{dir}" unless status.success?

    listed.split("\x0").select { |path| File.file?(File.join(dir, path)) }
  end

  # The unpacked package at +dir+ is a REUSE project the REUSE tool calls
  # compliant (REUSE Specification 3.3): every file has its copyright and
  # license, the frameworks and the bundle by the annotations NativeGem
  # wrote, and LICENSES/ holds each license's text, and no other.
  private def verify_licensing(gem, dir)
    output, status = @commands.capture2e("reuse", "--root", dir, "lint")
    raise Failure, "#{File.basename(dir)} is not REUSE compliant:\n#{output}" unless status.success?

    @out.puts "✅ #{gem.name}: REUSE compliant, #{Dir.glob('LICENSES/*.txt', base: dir).size} license texts"
  rescue Errno::ENOENT
    raise Failure, "reuse is not on PATH; bin/setup installs it"
  end

  # Each library the bundle in +dir+ loads, framework on macOS, whose
  # record names a source archive (ext/lota/licenses.rb) is in the gem,
  # with its license record, REUSE.toml's annotations of the library and
  # of the archive, and the archive itself, the one recorded, in sources/,
  # as its license asks.
  private def verify_sources(gem, dir)
    bundle = File.join(dir, gem.extension_file)
    libraries = native { @format.dependencies(bundle) }.map { |relative| File.basename(relative) }
    toml = File.read(File.join(dir, NativeGem::REUSE_TOML))
    sources = libraries.filter_map do |name|
      source = gem.native.licensing.framework_for(name).source or next
      archive = File.join(Licensing::SOURCES, source.name)
      library = File.join(File.dirname(gem.extension_file), @format.directory, name)
      verify_source(dir, toml, library, archive, source)
      archive
    end
    @out.puts "✅ #{gem.name}: #{sources.empty? ? 'no library needs' : 'carries'} its source " \
      "#{sources.uniq.join(', ')}".rstrip
  rescue Licensing::Unrecorded => e
    raise Failure, e.message
  end

  private def verify_source(dir, toml, library, archive, source)
    problems = []
    problems << "lacks #{library}" unless File.exist?(File.join(dir, library))
    [%(path = "#{@format.annotation(library)}"), %(path = "#{archive}")].each do |line|
      problems << "has no annotation #{line} in its REUSE.toml" unless toml.include?(line)
    end
    path = File.join(dir, archive)
    if !File.file?(path)
      problems << "lacks #{archive}, the source #{File.basename(library)}'s license asks for"
    elsif Digest::SHA256.file(path).hexdigest != source.sha256
      problems << "carries an #{archive} whose SHA-256 is not the #{source.sha256} recorded"
    end
    raise Failure, "#{File.basename(dir)} #{problems.join('; ')}" if problems.any?
  end

  # The bundle and each library it loads, in +dir+, load from +dir+ alone,
  # and on macOS pass strict signature verification.
  private def verify_native(gem, dir, where: "unpacked")
    bundle = File.join(dir, gem.extension_file)
    raise Failure, "#{gem.name} ships no #{gem.extension_file}" unless File.file?(bundle)

    escapes = native { @format.escapes(bundle, dir) }
    raise Failure, "#{gem.extension_file} would load from outside the gem:\n#{list(escapes)}" if escapes.any?

    verified = native { @format.verify(bundle) }
    @out.puts "✅ #{gem.name}: #{verified}, every library loads from the #{where} gem"
  end

  private def native
    yield
  rescue NativeFormat::Failure => e
    raise Failure, e.message
  end

  # Runs the installed executable as a player's shell would: lota
  # --version, then lota on each of the target's games, reporting the
  # libraries it loads.
  private def run_executable(gem, home, env, work)
    lota = File.join(home, "bin", gem.name)
    version = run!(env, Gem.ruby, lota, "--version", chdir: work)
    @out.puts "✅ #{gem.name} --version: #{version.strip}"

    guard = guard(work)
    printed = {}
    gem.games.each do |game|
      install_dependencies(game, env, work)
      run_env = env.merge(@format.report_environment, SILENT).merge(game.background ? BACKGROUND : {})
      output, status = with_focus(game) do
        @commands.capture2e(run_env, Gem.ruby, "-r", guard, lota, game_folder(game, work),
          *game.arguments, chdir: work)
      end
      printed[game.name] = verify_game(game, home, output, status, printed)
    end
  end

  # A game whose window takes the focus holds the desktop input lock
  # (the desktop_input_lock gem), since the gate's other checks may be running
  # windows of their own, and asks the person at the computer to step
  # away, since what they type would go to it. The lock's gem is loaded
  # only then, so a check whose games all stay in the background needs no
  # gem but Ruby's own, and one without the bundle, as Windows' delivery
  # check is, needs that gem installed.
  private def with_focus(game, &)
    return yield if game.background

    require "desktop_input_lock"
    DesktopInputLock.hold(&)
  end

  private def game_folder(game, work)
    return File.join(@root, game.folder) if game.folder

    folder = File.join(work, "games", game.name)
    FileUtils.mkdir_p(folder)
    game.files.each { |name, source| File.write(File.join(folder, name), source) }
    folder
  end

  private def guard(work)
    path = File.join(work, "guard.rb")
    File.write(path, self.class.guard(@root, format: @format))
    path
  end

  # Gives the GEM_HOME Lota went into the gems +game+ requires, and what
  # they depend on, as copies of the installed ones. Installing one with a C
  # extension again would build it, and a delivery runner may have no
  # compiler: prism, which Minitest depends on, comes with Ruby as a bundled
  # gem, which the isolated GEM_PATH hides. A dependency a default gem
  # satisfies is left to the default gem, which require sees from there. The
  # game's run proves the set loads.
  private def install_dependencies(game, env, work)
    return if game.gems.empty?

    specs = dependency_specs(game.gems).values
    specs.each { |spec| self.class.copy_gem(spec, env.fetch("GEM_HOME")) }
    @out.puts "✅ #{game.name}: copied #{specs.map(&:full_name).join(', ')}"
  end

  # The installed specification of each gem +names+ needs, and of each it
  # depends on that no default gem of this Ruby satisfies, by name.
  private def dependency_specs(names, specs = {})
    names.each do |name|
      next if specs.key?(name)

      spec = specs[name] = Gem::Specification.find_by_name(name)
      needed = spec.runtime_dependencies.reject { |dependency| default_gem?(dependency) }
      dependency_specs(needed.map(&:name), specs)
    end
    specs
  end

  # Whether a gem that comes with this Ruby satisfies +dependency+, so
  # every Ruby has it and nothing needs installing.
  private def default_gem?(dependency)
    Dir.glob(File.join(Gem.default_specifications_dir, "#{dependency.name}-*.gemspec")).any? do |file|
      spec = Gem::Specification.load(file)
      spec&.name == dependency.name && dependency.requirement.satisfied_by?(spec.version)
    end
  end

  # Checks a game's run, given what each game before it printed, and
  # returns what it printed.
  private def verify_game(game, home, output, status, before)
    printed = @format.printed(output).lines.grep_v(LOADED_FROM).join
    expected = game.expected(before)
    unless status.exitstatus == game.status && expected.match?(printed)
      raise Failure, "lota #{game.name} exited #{status.inspect}, expected #{game.status} and output matching " \
        "#{expected.inspect}, and printed:\n#{printed}"
    end

    outside = self.class.outside(output, home, format: @format)
    raise Failure, "lota #{game.name} loaded from outside the installed gem:\n#{list(outside)}" if outside.any?

    tests = self.class.summary(printed)&.then { |line| ", #{line}" }
    @out.puts "✅ lota #{game.name}: exited #{status.exitstatus}#{tests}, with Lota and " \
      "#{@format.ours(output).map { |path| File.basename(path) }.join(', ')} loaded from the installed gem"
    printed
  end

  # Runs each gem's smoke script in a process that sees only the packages.
  private def smoke(env:, load_paths:, gem_dirs:)
    includes = load_paths.flat_map { |path| ["-I", path] }
    gem_dirs.each do |gem, dir|
      root = File.expand_path(@root)
      run!(env, Gem.ruby, *includes, "-e", REQUIRE_ALL + ISOLATED, dir, root, chdir: Dir.tmpdir)
      output = run!(env, Gem.ruby, *includes, "-e", gem.smoke + ISOLATED, dir, root, chdir: Dir.tmpdir)
      @out.puts "✅ #{gem.name}: #{output.strip}"
    end
  end

  # An environment with no Bundler, no repository load path, and a gem
  # directory of its own that is the only one RubyGems sees: Ruby's default
  # gems still load, but no gem this machine installed does.
  private def isolated_env(home)
    UNBUNDLED.merge("GEM_HOME" => home, "GEM_PATH" => home)
  end

  private def run!(env, *command, chdir:)
    output, status = @commands.capture2e(env, *command, chdir:)
    raise Failure, "#{command.join(' ')} failed in #{chdir}:\n#{output}" unless status.success?

    output
  end

  private def list(paths)
    paths.sort.map { |path| "  #{path}" }.join("\n")
  end
end
