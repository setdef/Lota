# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/native_gem"
require "digest"
require "stringio"
require "desktop_input_lock"

# What PackageCheck does with a gem it built or was given, and with what the
# programs it runs answer: gem, git, reuse, ruby, and lota. A stand-in
# answers for them, and for the platform's format, so these run on every
# system; rake package:check and package:install run the real ones.
class PackageCheckRunsTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  Status = Struct.new(:success?, :exitstatus) do
    def inspect = "exit #{exitstatus}"
  end
  OK = Status.new(true, 0)
  FAILED = Status.new(false, 1)

  EXTENSION = "lib/tiny.#{RbConfig::CONFIG['DLEXT']}".freeze
  LIBRARY = "lib/frameworks/libfoo"
  ARCHIVE = "sources/foo.tar.gz"
  REFUSAL = "Tiny's source gem builds nothing."

  Source = Struct.new(:name, :sha256)
  Recorded = Struct.new(:source)

  # What stands in for Open3: it answers what each command printed and how it
  # ended, from what +answers+ has for the command's kind, and records each.
  class Commands
    attr_reader :ran

    def initialize(answers) = (@answers, @ran = answers, [])

    def capture2e(*command, **options)
      environment = command.first.is_a?(Hash) ? command.shift : {}
      @ran << [environment, command, options]
      @answers.fetch(kind(command)).call(environment, command, options)
    end

    alias_method :capture2, :capture2e

    private def kind(command)
      return :reuse if command.first == "reuse"
      return :git if command.first == "git"
      return :version if command.last == "--version"
      return :game if command.include?("-r")
      return :smoke if command.include?("-e")

      command[2].to_sym
    end
  end

  # What stands in for a NativeFormat.
  class Format
    attr_accessor :escaping, :library, :failure, :carried

    def initialize = (@escaping, @library, @carried = [], "libfoo", [])

    def dependencies(_bundle) = [File.join("frameworks", library)]
    def directory = "frameworks"
    def annotation(path) = path
    def report_environment = { "REPORT" => "1" }
    def report_libraries = ""
    def printed(output) = output.lines.grep_v(PackageCheck::LOADED_FROM).join
    def ours(_output) = carried
    def escapes(_bundle, _dir) = escaping

    def verify(_bundle)
      raise NativeFormat::Failure, failure if failure

      "checked the bundle"
    end
  end

  # What stands in for a NativeGem, which builds +package+.
  class Native
    attr_accessor :package, :record

    def initialize(record) = @record = record
    def build(_dir) = package
    def copies?(_file) = true
    def licensing = self
    def framework_for(name) = record.call(name)
  end

  def setup
    @format = Format.new
    @native = Native.new(-> (_name) { Recorded.new(Source.new("foo.tar.gz", Digest::SHA256.hexdigest("source"))) })
    @out = StringIO.new
  end

  # Writes the tree a check of tiny reads, its gemspec's files, and answers
  # the gems built from it, by :source and :native.
  def gems(root, native: {})
    write(root, "tree/lib/tiny.rb", "")
    source = build(root, "source", { "lib/tiny.rb" => "" })
    toml = %(path = "#{LIBRARY}"\npath = "#{ARCHIVE}"\n)
    whole = { "lib/tiny.rb" => "", EXTENSION => "bundle", LIBRARY => "library", ARCHIVE => "source" }
    files = whole.merge("REUSE.toml" => toml).merge(native).compact
    { source:, native: build(root, "native", files, platform: "arm64-darwin") }
  end

  # Builds a gem of +files+, each name to its text, in a folder of +root+.
  def build(root, folder, files, name: "tiny", platform: Gem::Platform::RUBY)
    dir = File.join(root, folder)
    files.each { |path, text| write(dir, path, text) }
    FileUtils.mkdir_p(dir)
    spec = Gem::Specification.new do |gem|
      gem.name = name
      gem.version = "0.1.0"
      gem.authors = ["Lota's tests"]
      gem.summary = "A gem for PackageCheck's tests."
      gem.license = "MIT"
      gem.homepage = "https://example.com/#{name}"
      gem.required_ruby_version = ">= 4.0"
      gem.files = files.keys
      gem.platform = platform
    end
    Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) do
      Dir.chdir(dir) { File.join(dir, Gem::Package.build(spec, true, false)) }
    end
  end

  # The answers of programs that all do what a good gem has them do.
  def answers(built)
    {
      build: lambda do |_env, command, _options|
        FileUtils.cp(built.fetch(:source), command.last)
        ["  Successfully built RubyGem\n", OK]
      end,
      install: lambda do |env, command, _options|
        return ["ERROR: #{REFUSAL}\n", FAILED] if command.last.end_with?("tiny.gem")

        Gem::Package.new(command.last).extract_files(File.join(env.fetch("GEM_HOME"), "gems/tiny-0.1.0-arm64-darwin"))
        ["Successfully installed\n", OK]
      end,
      git: -> (*) { ["lib/tiny.rb\0lib/gone.rb\0", OK] },
      reuse: -> (*) { ["", OK] },
      smoke: -> (*) { ["tiny loads\n", OK] },
      version: -> (*) { ["lota 0.1.0\n", OK] },
      game: -> (*) { ["", OK] },
    }
  end

  def check(root, commands, games: [])
    target = PackageCheck::Target.new(name: "tiny", dir: ".", packaged: ["lib"], native_packaged: ["REUSE.toml", "sources"],
      extension: "lib/tiny", native: @native, refusal: REFUSAL, smoke: "puts :loaded\n", games:)
    PackageCheck.new(root: File.join(root, "tree"), gems: [target], out: @out, format: @format, commands:)
  end

  # Yields the gems and the answers of a check of them, each of which a test
  # may change first.
  def in_gems(native: {})
    in_tree do |root|
      built = gems(root, native:)
      @native.package = built.fetch(:native)
      yield root, built, answers(built)
    end
  end

  def fast_failure(native: {}, **changed)
    in_gems(native:) do |root, _, answers|
      return assert_raises(PackageCheck::Failure) { check(root, Commands.new(answers.merge(changed))).fast }.message
    end
  end

  def test_the_fast_check_refuses_the_source_gem_and_loads_the_precompiled_one_from_its_package
    in_gems do |root, _, answers|
      commands = Commands.new(answers)

      check(root, commands).fast

      assert_equal <<~OUT, @out.string.gsub(/tiny-0\.1\.0(-arm64-darwin)?|tiny(?=: \d)/, "GEM")
        ✅ GEM: 1 files, none missing, no development files
        ✅ tiny (source): gem install stops, naming the precompiled gem
        ✅ GEM: 5 files, none missing, no development files
        ✅ tiny: REUSE compliant, 0 license texts
        ✅ tiny: carries its source sources/foo.tar.gz
        ✅ tiny: checked the bundle, every library loads from the unpacked gem
        ✅ tiny: tiny loads
      OUT
      smoke = commands.ran.select { |_, command, _| command.include?("-e") }
      assert_equal 2, smoke.size
      smoke.each do |env, command, options|
        assert_equal env.fetch("GEM_HOME"), env.fetch("GEM_PATH")
        assert_nil env.fetch("BUNDLE_GEMFILE")
        assert command[command.index("-I") + 1].end_with?("/unpacked/tiny-0.1.0-arm64-darwin/lib"), command.inspect
        assert_equal Dir.tmpdir, options.fetch(:chdir)
      end
    end
  end

  def test_a_source_gem_that_stops_with_another_message_fails
    message = fast_failure(install: -> (*) { ["ERROR: no compiler\n", FAILED] })

    assert_equal "tiny's source gem did not stop with its message:\nERROR: no compiler\n", message
  end

  def test_a_program_that_fails_is_named_with_where_it_ran_and_what_it_printed
    message = fast_failure(build: -> (*) { ["ERROR: no gemspec\n", FAILED] })

    assert_match(/gem_command\.rb build tiny\.gemspec --output \S+ failed in \S+:\nERROR: no gemspec\n\z/, message)
  end

  def test_a_package_that_reuse_refuses_or_cannot_check_fails
    assert_equal "tiny-0.1.0-arm64-darwin is not REUSE compliant:\nno license\n",
      fast_failure(reuse: -> (*) { ["no license\n", FAILED] })
    assert_equal "reuse is not on PATH; bin/setup installs it",
      fast_failure(reuse: -> (*) { raise Errno::ENOENT, "reuse" })
  end

  def test_a_tree_git_cannot_list_fails
    assert_match(/\Agit ls-files failed in /, fast_failure(git: -> (*) { ["", FAILED] }))
  end

  def test_a_package_that_lacks_a_file_of_the_tree_or_ships_one_of_its_own_fails
    in_gems(native: { "NOTES" => "" }) do |root, _, answers|
      write(root, "tree/lib/more.rb", "")
      listed = -> (*) { ["lib/tiny.rb\0lib/more.rb\0", OK] }
      installed = answers.merge(git: -> (*) { ["lib/tiny.rb\0", OK] })

      error = assert_raises(PackageCheck::Failure) { check(root, Commands.new(installed)).fast }
      assert_equal "tiny-0.1.0-arm64-darwin ships development files:\n  NOTES", error.message
      error = assert_raises(PackageCheck::Failure) { check(root, Commands.new(answers.merge(git: listed))).fast }
      assert_includes error.message, "lacks files the repository loads (git add them, or add them to spec.files):\n  lib/more.rb"
    end
  end

  def test_a_library_with_no_recorded_license_fails
    @native.record = -> (_name) { raise Licensing::Unrecorded, "libfoo has no recorded license" }

    assert_equal "libfoo has no recorded license", fast_failure
  end

  def test_a_library_with_no_source_needs_no_archive
    @native.record = -> (_name) { Recorded.new(nil) }

    in_gems do |root, _, answers|
      check(root, Commands.new(answers)).fast

      assert_includes @out.string, "✅ tiny: no library needs its source\n"
    end
  end

  # Each thing a license that asks for source needs: the library, its
  # annotation and the archive's, and the archive recorded.
  def test_a_library_that_asks_for_its_source_needs_it_in_the_gem
    {
      { LIBRARY => nil } => "lacks #{LIBRARY}",
      { ARCHIVE => nil } => "lacks #{ARCHIVE}, the source libfoo's license asks for",
      { ARCHIVE => "another" } => "carries an #{ARCHIVE} whose SHA-256 is not the " \
        "#{Digest::SHA256.hexdigest('source')} recorded",
      { "REUSE.toml" => "" } => "has no annotation path = \"#{LIBRARY}\" in its REUSE.toml; " \
        "has no annotation path = \"#{ARCHIVE}\" in its REUSE.toml",
    }.each do |native, problem|
      assert_equal "tiny-0.1.0-arm64-darwin #{problem}", fast_failure(native:)
    end
  end

  def test_a_gem_with_no_bundle_or_one_that_loads_from_outside_it_or_does_not_verify_fails
    @native.record = -> (_name) { Recorded.new(nil) }
    assert_equal "tiny ships no #{EXTENSION}", fast_failure(native: { EXTENSION => nil })

    @format.escaping = ["rpath /usr/local/lib"]
    assert_equal "#{EXTENSION} would load from outside the gem:\n  rpath /usr/local/lib", fast_failure

    @format.escaping = []
    @format.failure = "codesign failed"
    assert_equal "codesign failed", fast_failure
  end

  # What a game run reports of the libraries it loaded, for a run that
  # loaded Lota and its libraries from the GEM_HOME +env+ names.
  def loaded(env, lota: nil)
    gem = File.join(File.realpath(env.fetch("GEM_HOME")), "gems/tiny-0.1.0-arm64-darwin/lib")
    @format.carried = ["#{gem}/lota/frameworks/libfoo", "#{gem}/lota/native.bundle"]
    "lota-package-check: lota loaded from #{lota || "#{gem}/lota.rb"}\n"
  end

  def game(name, **) = PackageCheck::Game.new(name:, folder: nil, files: {}, gems: [], arguments: [], output: //, status: 0, **)

  def deliver(root, built, answers, games:)
    check(root, Commands.new(answers), games:).deliver([built.fetch(:native)])
  end

  def test_delivery_installs_the_gem_and_runs_lota_on_each_game_from_it
    in_gems do |root, built, answers|
      seen = []
      played = lambda do |env, command, options|
        lota = command.index("-r") + 2
        folder = command[lota + 1]
        main = File.join(folder, "main.rb")
        arguments = command.drop(lota + 2)
        guard = File.read(command[lota - 1])
        seen << { env:, folder:, arguments:, guard:, main: File.file?(main) && File.read(main) }
        assert_equal File.join(options.fetch(:chdir), "games/written"), folder if seen.size == 1
        ["#{(seen.size == 1) ? "ready\n" : "2 runs, 3 assertions, 0 failures, 0 errors, 1 skips\n"}#{loaded(env)}", OK]
      end
      written = game("written", files: { "main.rb" => "quit\n" }, output: /\Aready\n\z/, arguments: ["--fast"])
      kept = game("kept", folder: "games/kept", output: -> (printed) { /2 runs/ if printed == { "written" => "ready\n" } },
        background: false)
      held = 0
      holding = -> (&block) { (held += 1) && block.call }

      replacing(DesktopInputLock, :hold, holding) { deliver(root, built, answers.merge(game: played), games: [written, kept]) }

      first, second = seen
      assert_equal "quit\n", first.fetch(:main)
      assert_equal ["--fast"], first.fetch(:arguments)
      assert_equal File.join(root, "tree/games/kept"), second.fetch(:folder)
      assert_includes first.fetch(:guard), "lota-package-check: lota loaded from"
      assert_equal "1", first.fetch(:env).fetch("REPORT")
      assert_equal PackageCheck::SILENT.fetch("ALSOFT_CONF"), first.fetch(:env).fetch("ALSOFT_CONF")
      assert_equal "1", first.fetch(:env).fetch("SDL_MAC_BACKGROUND_APP")
      refute second.fetch(:env).key?("SDL_MAC_BACKGROUND_APP")
      assert_equal 1, held, "only the game that takes the focus holds the desktop"
      assert_includes @out.string, "✅ tiny: checked the bundle, every library loads from the installed gem\n"
      assert_includes @out.string, "✅ tiny --version: lota 0.1.0\n"
      assert_includes @out.string, "✅ lota written: exited 0, with Lota and libfoo, native.bundle loaded from the installed gem\n"
      assert_includes @out.string, "✅ lota kept: exited 0, 2 runs, 3 assertions, 0 failures, 0 errors, 1 skips, with Lota"
      assert_includes @out.string, "✅ tiny: tiny loads\n"
    end
  end

  def delivery_failure(game:, output:, status: OK, lota: nil)
    in_gems do |root, built, answers|
      played = -> (env, *) { ["#{output}#{loaded(env, lota:)}", status] }

      return assert_raises(PackageCheck::Failure) { deliver(root, built, answers.merge(game: played), games: [game]) }.message
    end
  end

  def test_a_game_that_ends_with_another_status_or_prints_something_else_fails
    wanted = game("g", output: /\Aready\n\z/, status: 3)

    assert_equal "lota g exited exit 0, expected 3 and output matching /\\Aready\\n\\z/, and printed:\nready\n",
      delivery_failure(game: wanted, output: "ready\n")
    assert_includes delivery_failure(game: wanted, output: "crash\n", status: Status.new(false, 3)), "printed:\ncrash\n"
  end

  def test_a_game_that_loaded_lota_from_elsewhere_fails
    message = delivery_failure(game: game("g"), output: "", lota: "/repository/lib/lota.rb")

    assert_equal "lota g loaded from outside the installed gem:\n  Lota from /repository/lib/lota.rb", message
  end

  # An installed gem's specification, as far as copying it goes.
  Installed = Struct.new(:name, :base_dir, :runtime_dependencies) do
    def full_name = "#{name}-1.0"
    def full_gem_path = File.join(base_dir, "gems", full_name)
    def loaded_from = File.join(base_dir, "specifications", "#{full_name}.gemspec")
    # A gem with no extension has no folder of them.
    def extension_dir = File.join(base_dir, "extensions", full_name)
  end

  # The gems a game needs are copied beside Lota, with what they need in
  # turn, each once, even where they need each other, and what comes with
  # Ruby left to it.
  def test_a_games_gems_and_what_they_depend_on_are_copied_into_the_gem_home
    in_gems do |root, built, answers|
      base = File.join(root, "installed")
      dependency = -> (name) { Gem::Dependency.new(name, ">= 0") }
      specs = { "a" => %w[b c json], "b" => %w[c], "c" => %w[a] }.to_h do |name, needed|
        spec = Installed.new(name, base, needed.map(&dependency))
        write(base, "gems/#{spec.full_name}/lib/#{name}.rb")
        write(base, "specifications/#{spec.full_name}.gemspec")
        [name, spec]
      end
      copied = nil
      played = lambda do |env, *|
        copied = Dir.glob("{gems,specifications,extensions}/{a,b,c,json}-*", base: env.fetch("GEM_HOME")).sort
        [loaded(env), OK]
      end

      replacing(Gem::Specification, :find_by_name, -> (name) { specs.fetch(name) }) do
        deliver(root, built, answers.merge(game: played), games: [game("g", gems: %w[a])])
      end

      installed = %w[a b c].map { |name| "gems/#{name}-1.0" }
      described = %w[a b c].map { |name| "specifications/#{name}-1.0.gemspec" }
      assert_equal installed + described, copied
      assert_includes @out.string, "✅ g: copied a-1.0, b-1.0, c-1.0\n"
    end
  end

  # A specification of Ruby's own that doesn't load says nothing of what
  # comes with Ruby, so the dependency it names is copied.
  def test_a_default_specification_that_does_not_load_satisfies_no_dependency
    in_gems do |root, built, answers|
      base = File.join(root, "installed")
      defaults = File.join(root, "defaults")
      write(defaults, "b-9.gemspec", "nil\n")
      specs = { "a" => [Gem::Dependency.new("b", ">= 0")], "b" => [] }.to_h do |name, needed|
        spec = Installed.new(name, base, needed)
        write(base, "specifications/#{spec.full_name}.gemspec")
        [name, spec]
      end

      replacing(Gem::Specification, :find_by_name, -> (name) { specs.fetch(name) }) do
        replacing(Gem, :default_specifications_dir, -> { defaults }) do
          capture_io { deliver(root, built, answers.merge(game: -> (env, *) { [loaded(env), OK] }), games: [game("g", gems: %w[a])]) }
        end
      end

      assert_includes @out.string, "✅ g: copied a-1.0, b-1.0\n"
    end
  end
end
