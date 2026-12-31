# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require "bundler" # before a build loads it, since loading it changes ENV, which a test has to leave as it was
require "rubygems/package"
require "tmpdir"
require "rake"
require_relative "../callback_helper"
require_relative "../replaced_method"
require_relative "../../tasks/gem_kind"
require_relative "../../tasks/lota_gem"

# LotaGem (rake package:app) writes the project of the gem that developers
# install, as lota fuse writes a game's. Building it with the real Fledge,
# installing it, and running a game from it is .github/app_gem.sh's, on a
# computer that can build one.
class LotaGemTest < Minitest::Test
  # Building the app reads the conf.rb it writes for it, as lota fuse reads
  # a game's, in this process, which defines Lota.conf. Booting reads no
  # conf.rb while it is defined, so CallbackHelper takes it away again.
  include CallbackHelper
  include ReplacedMethod

  FULL_NAME = "lota-#{Lota::VERSION}-arm64-darwin"

  def setup
    super
    @out = Dir.mktmpdir("lota-gem-test")
  end

  def teardown
    FileUtils.remove_entry(@out)
    super
  end

  def app(library = File.join(@out, "#{FULL_NAME}.gem"))
    LotaGem.new(library, @out, platform: "arm64-darwin")
  end

  # Writes a gem of Lota's name into the folder +into+, that holds +files+,
  # and those of +contents+ with the bytes it gives each, and returns its path.
  def gem(*files, into: @out, contents: {})
    contents = files.to_h { |file| [file, "{}"] }.merge(contents)
    Dir.chdir(Dir.mktmpdir("gem", @out)) do
      contents.each do |file, bytes|
        FileUtils.mkdir_p(File.dirname(file))
        File.binwrite(file, bytes)
      end
      spec = Gem::Specification.new("lota", Lota::VERSION) do |gem|
        gem.platform = "arm64-darwin"
        gem.summary = "A gem of Lota's tests"
        gem.authors = ["Lota's tests"]
        gem.files = contents.keys
      end
      path = File.join(into, "#{FULL_NAME}.gem")
      capture_io { Gem::Package.build(spec, true, false, path) }
      path
    end
  end

  # The gem of the app and the library gem have one file name, so only what
  # is in them tells them apart.
  def test_the_two_gems_of_one_name_are_told_apart_by_what_they_hold
    assert GemKind.app?(gem("libexec/fledge.cfg", "libexec/lib/ruby/gems/4.1.0/gems/#{FULL_NAME}/notices.json"))
    refute GemKind.app?(gem("lib/lota.rb", "notices.json"))
  end

  # Where Fledge puts the file of a gem that an app ships, in the app's gem.
  CACHE = "lib/ruby/gems/4.1.0/cache/#{FULL_NAME}.gem"

  def test_the_library_is_read_from_the_apps_gem_on_every_platform
    ["libexec/#{CACHE}", "libexec/ruby/#{CACHE}"].each do |file|
      assert_equal "the library", GemKind.library(gem("libexec/fledge.cfg", contents: { file => "the library" }))
    end
    assert_nil GemKind.library(gem("libexec/fledge.cfg", "libexec/lib/ruby/gems/4.1.0/cache/rake-13.3.1.gem"))
  end

  def test_the_app_is_a_console_app_of_one_program_whose_gem_is_lota
    nodes = app.__send__(:fledge_nodes, LotaGem::NAME, LotaGem::IDENTITY, LotaGem::IDENTITY).map(&:to_s)

    assert_includes nodes, 'name "lota"'
    assert_includes nodes, %(version "#{Lota::VERSION}")
    assert_equal ['program "main.rb" name="lota"'], nodes.grep(/\Aprogram /)
    assert_includes nodes, "packages {\n    rubygems \"lota\"\n}"
    assert_includes nodes, 'license "AGPL-3.0-or-later"'
    assert_empty nodes.grep(/\A(?:kind|identifier) /), "a program node has these, and a console app needs neither"
  end

  def test_the_programs_script_is_ruby
    assert RubyVM::InstructionSequence.compile(LotaGem::SCRIPT)
  end

  # Fledge, here, writes an app's archive and its two gems. The gem of this
  # platform is the file APP_GEM.
  BUNDLE = <<~'RUBY'
    lockfile = "#{ENV.fetch('BUNDLE_GEMFILE')}.lock"
    if ARGV.first == "lock"
      File.write(lockfile, "CHECKSUMS\n  bundler (9.9.9) sha256=ab\n  lota (VERSION-arm64-darwin)\n\nBUNDLED WITH\n  9.9.9\n")
    elsif ARGV.first == "exec"
      out = ARGV[ARGV.index("--out") + 1]
      gem = File.binread("APP_GEM")
      { "lota-arm64-darwin.tar.gz" => "", "lota-VERSION-arm64-darwin.gem" => gem, "lota-VERSION.gem" => "" }.each do |name, bytes|
        File.binwrite(File.join(out, name), bytes)
        File.write(File.join(out, "#{name}.sha256"), "")
        puts File.join(out, name)
      end
    end
  RUBY

  # The LotaGem of the gem at +library+, for which Fledge writes the gem at
  # +app_gem+.
  def building(library, app_gem)
    bundle = File.join(@out, "bundle.rb")
    File.write(bundle, BUNDLE.gsub("VERSION", Lota::VERSION).sub("APP_GEM", app_gem))
    app(library).tap do |lota|
      lota.instance_variable_set(:@bundle, [RbConfig.ruby, bundle])
      lota.define_singleton_method(:write_notices) { |_gem| nil }
    end
  end

  # A folder of its own, since a library and the app's gem have one file name.
  def folder(name)
    File.join(@out, name).tap { |path| FileUtils.mkdir_p(path) }
  end

  def library_gem
    gem("notices.json", "LICENSES/AGPL-3.0-or-later.txt", into: folder("library"))
  end

  def test_the_build_keeps_the_gem_of_this_platform_and_the_bundler_of_lotas_ruby
    library = library_gem
    lota = building(library, gem("libexec/fledge.cfg", into: folder("built"), contents: { "libexec/#{CACHE}" => File.binread(library) }))
    built = nil
    capture_io { built = lota.call }

    assert_equal File.join(@out, "#{FULL_NAME}.gem"), built
    refute_path_exists File.join(@out, "lota-#{Lota::VERSION}.gem")
    refute_path_exists File.join(@out, "lota-#{Lota::VERSION}.gem.sha256")
    assert_equal LotaGem::SCRIPT, File.read(File.join(lota.project, "main.rb"))
    lockfile = File.read(File.join(lota.project, "Gemfile.lock"))

    refute_match(/bundler|BUNDLED/, lockfile)
    assert_match(/^  lota \(#{Lota::VERSION}-arm64-darwin\) sha256=\h{64}$/, lockfile)
  end

  # Fledge has to find in the app's gem the library that a project with
  # gem "lota" needs.
  def test_an_apps_gem_without_the_very_library_it_was_built_from_is_refused
    library = library_gem
    [{}, { "libexec/#{CACHE}" => "another library" }].each do |contents|
      lota = building(library, gem("libexec/fledge.cfg", into: folder("built"), contents:))

      error = assert_raises(LotaGem::Error) { capture_io { lota.call } }
      assert_includes error.message, "#{FULL_NAME}.gem"
      assert_includes error.message, library
    end
  end

  # A build that shipped the app's gem in the place of the library would put
  # a second Ruby in every app.
  def test_the_gem_of_the_app_is_refused_where_the_library_goes
    bundle = File.join(@out, "bundle.rb")
    File.write(bundle, BUNDLE.gsub("VERSION", Lota::VERSION))
    lota = app(gem("libexec/fledge.cfg"))
    lota.instance_variable_set(:@bundle, [RbConfig.ruby, bundle])

    error = assert_raises(LotaGem::Error) { capture_io { lota.call } }
    assert_includes error.message, "cannot give them"
  end

  # rake package:app, loaded once: Ruby's coverage counts only the last load
  # of a file, so with a load for each test, the lines counted would be those
  # that whichever test ran last had run.
  def self.package_app_task
    @package_app_task ||= Rake.with_application do
      Rake.load_rakefile(File.expand_path("../../tasks/lota_gem.rake", __dir__))
    end["package:app"]
  end

  # Runs rake package:app with +arguments+, where LotaGem.new gives +built+,
  # and returns what it was given and what the task printed.
  def package_app(*, built:)
    given = nil
    replacement = lambda do |*values|
      given = values
      built
    end
    out, err = capture_io do
      replacing(LotaGem, :new, replacement) do
        task = self.class.package_app_task
        task.reenable
        begin
          task.invoke(*)
        rescue SystemExit => e
          warn "exited with #{e.status}"
        end
      end
    end
    [given, out, err]
  end

  def test_the_task_builds_the_gem_from_the_library_it_is_given
    given, out, = package_app("pkg/library.gem", built: Struct.new(:call).new("dist/gem/lota.gem"))

    assert_equal [File.expand_path("pkg/library.gem"), "dist/gem"], given
    assert_equal "✅ Built dist/gem/lota.gem\n", out
  end

  def test_the_task_says_why_it_built_nothing
    refusing = Object.new
    refusing.define_singleton_method(:call) { raise LotaGem::Error, "found no installed gem" }
    given, _, err = package_app(built: refusing)

    assert_nil given.first
    assert_equal "rake package:app: found no installed gem\nexited with 1\n", err
  end
end
