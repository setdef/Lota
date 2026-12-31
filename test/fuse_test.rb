# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
# Bundler writes variables of its own as it loads, which a build has it do
# inside a test where nothing loaded it before, as on Windows.
require "bundler"
require "digest"
require "json"
require "lota/fuse"
require "rubygems/package"
require "tmpdir"

module Lota
  # Lota::Fuse writes the Fledge project of an app of Lota's own and runs
  # fledge build in it (doc/contributors/design/packaging.md). Fledge comes
  # from a gem server and builds an app for minutes, so here a fake bundle
  # stands in for Bundler, recording each command it is given and running the
  # program after exec, and a fake fledge records its arguments and folder and
  # reports a path, as Fledge reports each file it writes. Each records the
  # Gemfile Bundler is pointed at. Everything Fuse writes is real and read
  # back as written. The real build is CI's (.github/workflows/fuse.yml).
  #
  # Each Lota gem here is a real gem file, with what Fuse reads from the gem
  # it ships, the manifest of its notices and its license texts, as
  # NativeGem writes them, and a file that tells one copy from another.
  class FuseTest < Minitest::Test
    include CallbackHelper

    PLATFORM = "arm64-darwin"

    ROOT = File.expand_path("..", __dir__)

    # The folder that a build's app is written from.
    APP = {
      "conf.rb" => "def Lota.conf(t)\n  t.identity = \"SampleApp\"\n  t.title = \"Sample App\"\nend\n",
      "main.rb" => "def Lota.load(_arguments) = nil\n",
    }.freeze

    # What the manifest of each gem here names: one work compiled into the
    # extension and OpenAL Soft beside it, with its source.
    COMPONENTS = [
      {
  "name" => "LÖVE",
  "version" => "12.0",
  "license" => ["Zlib"],
  "copyright" => ["2006-2026 LOVE Development Team"],
  "credit" => nil,
  "file" => "lib/lota/native.bundle",
  "separate" => false,
  "source" => nil,
  },
      {
  "name" => "OpenAL Soft",
  "version" => "1.24.3",
  "license" => ["LGPL-2.0-or-later"],
  "copyright" => ["2009 by Chris Robinson."],
  "credit" => nil,
  "file" => "lib/lota/frameworks/OpenAL-Soft.framework",
  "separate" => true,
  "source" => {
  "file" => "sources/openal-soft-1.24.3.tar.bz2",
  "url" => "https://openal-soft.org/x.tar.bz2",
  "sha256" => "ab",
  "license" => ["LGPL-2.0-or-later"],
  },
  },
  ].freeze

    # Writes a Lota gem for +platform+ at +path+, whose marker.txt holds
    # +marker+, with no manifest if +manifest+ is false.
    def lota_gem(path, marker, platform: PLATFORM, manifest: true)
      Dir.mktmpdir("lota-fuse-gem") do |dir|
        files = { "marker.txt" => marker }
        files["notices.json"] = JSON.generate("components" => COMPONENTS) if manifest
        %w[AGPL-3.0-or-later Zlib].each { |id| files["LICENSES/#{id}.txt"] = File.read(File.join(ROOT, "LICENSES/#{id}.txt")) }
        files["LICENSES/LGPL-2.0-or-later.txt"] = File.read(File.join(ROOT, "ext/lota/licenses/LICENSE-LGPL-2.0-or-later.txt"))
        files.each do |name, content|
          FileUtils.mkdir_p(File.dirname(File.join(dir, name)))
          File.write(File.join(dir, name), content)
        end
        spec = Gem::Specification.new do |gem|
          gem.name = "lota"
          gem.version = Lota::VERSION
          gem.platform = Gem::Platform.new(platform)
          gem.summary = "A Lota gem for Lota::Fuse's tests"
          gem.authors = ["Lota's tests"]
          gem.files = files.keys
        end
        FileUtils.mkdir_p(File.dirname(path))
        Dir.chdir(dir) { Gem::Package.build(spec, true, false, path) }
      end
      path
    end

    # The marker.txt of the Lota gem at +path+.
    def marker(path)
      Dir.mktmpdir("lota-fuse-marker") do |dir|
        Gem::Package.new(path).extract_files(dir, "marker.txt")
        File.read(File.join(dir, "marker.txt"))
      end
    end

    def setup
      super
      @root = Dir.mktmpdir("lota-fuse-test")
      @app = File.join(@root, "app")
      @dist = File.join(@root, "dist")
      @bin = File.join(@root, "bin")
      @log = File.join(@root, "log")
      FileUtils.mkdir_p([@app, @bin])
      APP.each { |name, text| File.write(File.join(@app, name), text) }
      @gem = lota_gem(File.join(@root, "lota-#{Lota::VERSION}-arm64-darwin.gem"), "not really Lota")
      fake("bundle", <<~'RUBY')
        log "bundle #{ARGV.join(' ')} with #{ENV['BUNDLE_GEMFILE']}"
        run_fake if ARGV.first == "exec"
      RUBY
      fake("fledge", <<~'RUBY')
        log "fledge #{ARGV.join(' ')} in #{Dir.pwd} with #{ENV['BUNDLE_GEMFILE']}"
        puts "#{ARGV[2]}/Sample App-arm64-darwin.app"
      RUBY
    end

    def teardown
      FileUtils.remove_entry(@root) if @root
      super
    end

    # The checksums of a lockfile that Bundler writes for a gem in
    # <tt>vendor/cache</tt>.
    LOCKED = "CHECKSUMS\n  lota (#{Lota::VERSION}-#{PLATFORM})\n".freeze

    # Writes the fake program +name+, a Ruby script of +body+, so that it
    # runs on every system. In it, log adds a line to the tests' log, and
    # run_fake runs the fake that <tt>bundle exec</tt> names, and exits as
    # it does. A fake bundle leaves a lockfile when it's told to lock, as
    # Bundler does, that locks Lota for PLATFORM.
    def fake(name, body)
      File.write(File.join(@bin, "#{name}.rb"), <<~SCRIPT)
        require "rbconfig"
        def log(line) = File.open(#{@log.dump}, "ab") { |file| file.write("\#{line}\\n") }
        def run_fake
          system(RbConfig.ruby, File.join(__dir__, "\#{ARGV[1]}.rb"), *ARGV.drop(2))
          exit $?.exitstatus
        end
        lockfile = "\#{ENV['BUNDLE_GEMFILE']}.lock"
        File.write(lockfile, #{LOCKED.dump}) if #{(name == 'bundle').inspect} && ARGV.first == "lock" && !File.exist?(lockfile)
        #{body}
      SCRIPT
    end

    def fuse(platform: PLATFORM, gem_file: @gem, bundle: [RbConfig.ruby, File.join(@bin, "bundle.rb")])
      Fuse.new(@app, out: @dist, identifier: "com.example.SampleApp", app_version: "1.2.3", platform:, gem_file:, bundle:)
    end

    def project(*names)
      File.join(@dist, "fuse-project", *names)
    end

    def read(*names)
      File.read(project(*names))
    end

    def tools(*names)
      File.join(@dist, "fuse-tools", *names)
    end

    # What a build says before Bundler gets Fledge.
    def announcement
      "Fledge #{Fuse.fledge_version} builds the app. Unless it is in #{Fuse::Fledge.cache} already, " \
        "Bundler downloads it there from https://rubygems.org, about 30 MB.\n"
    end

    def test_a_build_locks_the_project_installs_fledge_and_runs_it_in_the_project
      paths = nil
      stdout, stderr = capture_io { paths = fuse.call }

      assert_equal ["#{@dist}/Sample App-arm64-darwin.app"], paths
      assert_equal ["#{@dist}/Sample App-arm64-darwin.app\n", announcement], [stdout, stderr]
      assert_equal <<~LOG, File.read(@log)
        bundle lock --add-checksums with #{project('Gemfile')}
        bundle install with #{tools('Gemfile')}
        bundle exec fledge build --out #{@dist} with #{tools('Gemfile')}
        fledge build --out #{@dist} in #{File.realpath(project)} with #{tools('Gemfile')}
      LOG
    end

    # Fledge puts what is in the project in the app, so Fledge's own Gemfile
    # is beside it.
    def test_fledge_runs_from_a_gemfile_outside_the_project
      capture_io { fuse.call }

      assert_equal %w[Gemfile Gemfile.lock], Dir.children(tools).sort
      assert_equal <<~RUBY, File.read(tools("Gemfile"))
        # frozen_string_literal: true

        # Written by Lota's tools, which write it again on every build. Fledge
        # runs from this bundle, apart from the project's, so that it is none
        # of the app's gems.
        source "https://rubygems.org"

        gem "fledge", "#{Fuse::FLEDGE_REF.delete_prefix('v')}"
      RUBY
    end

    def test_the_project_holds_what_fledge_needs_and_the_apps_folder
      FileUtils.mkdir_p(project)
      File.write(project("left.rb"), "an earlier build's")
      capture_io { fuse.call }

      assert_equal <<~RUBY, read("Gemfile")
        # frozen_string_literal: true

        # Written by Lota's tools, which write it again on every build.
        source "https://rubygems.org"

        gem "lota", "#{Lota::VERSION}"
      RUBY
      assert_equal "CHECKSUMS\n  lota (#{Lota::VERSION}-arm64-darwin) sha256=#{Digest::SHA256.file(@gem).hexdigest}\n", read("Gemfile.lock")
      assert_equal <<~KDL, read("fledge.kdl")
        // Written by Lota's tools, which write it again on every build.
        name "Sample App"
        kind "windowed"
        identifier "com.example.SampleApp"
        ship-ignored "game/SampleApp" "NOTICES.txt"
        version "1.2.3"
      KDL
      assert_equal "not really Lota", marker(project("vendor", "cache", File.basename(@gem)))
      assert_equal APP, APP.to_h { |name, _| [name, read("game", "SampleApp", name)] }
      files = Dir.glob("**/*", File::FNM_DOTMATCH, base: project).select { |name| File.file?(project(name)) }
      assert_equal %W[
        Gemfile
        Gemfile.lock
        NOTICES.txt
        fledge.kdl
        game/SampleApp/conf.rb
        game/SampleApp/main.rb
        main.rb
        vendor/cache/#{File.basename(@gem)}
      ], files.sort
    end

    def test_the_entry_script_starts_the_game_fused_with_yjit
      capture_io { fuse.call }

      assert_equal <<~RUBY, read("main.rb")
        # frozen_string_literal: true

        # Written by Lota's tools. Starts the game in game/SampleApp fused, as a
        # shipped game starts, which starts again in this process when it
        # restarts (Lota::Boot#call).
        RubyVM::YJIT.enable if defined?(RubyVM::YJIT.enable)
        require "lota"
        exit Lota::Boot.new(File.join(__dir__, "game", "SampleApp"), ARGV, fused: true).call
      RUBY
    end

    # Bundler refuses a Fledge whose SHA-256 isn't the one locked for it.
    def test_the_pinned_fledge_is_locked_with_a_checksum_for_each_platform
      capture_io { fuse.call }
      text = File.read(tools("Gemfile.lock"))
      locked = Fuse::Lockfile.parse(text)

      assert_equal [Fuse::FLEDGE_REF.delete_prefix("v")], locked.versions("fledge")
      assert_equal Fuse::PLATFORMS.sort, locked.platforms.sort
      Fuse::PLATFORMS.each do |platform|
        assert_match(/^  fledge \(#{Regexp.escape(locked.versions('fledge').first)}-#{platform}\) sha256=\h{64}$/, text)
      end
    end

    def test_fledge_is_kept_in_a_cache_beside_its_own
      assert_equal "/caches/lota/fledge", Fuse::Fledge.cache({ "XDG_CACHE_HOME" => "/caches" })
      assert_equal File.join(Dir.home, ".cache/lota/fledge"), Fuse::Fledge.cache({ "XDG_CACHE_HOME" => "" })

      fake("bundle", <<~'RUBY')
        log "#{ARGV.first} in #{ENV['BUNDLE_PATH']}"
      RUBY
      capture_io { fuse.call }

      assert_equal ["lock in \n", "install in #{Fuse::Fledge.cache}\n", "exec in #{Fuse::Fledge.cache}\n"], File.read(@log).lines
    end

    def test_identities_become_folder_names_every_system_takes
      assert_equal "SampleGame", Fuse.folder_name("SampleGame")
      assert_equal "Sample Game_ Deluxe_2", Fuse.folder_name("Sample Game: Deluxe/2")
      assert_equal "a_b_c_d_e_f_g_h", Fuse.folder_name("a<b>c\"d\\e|f?g*h")
      assert_equal "tab_", Fuse.folder_name("tab\t")
      assert_equal "game", Fuse.folder_name("game. .")
      assert_equal "CON_", Fuse.folder_name("CON")
      assert_equal "lpt1.txt_", Fuse.folder_name("lpt1.txt")
      assert_equal "lotagame", Fuse.folder_name("...")
      assert_equal "app", Fuse.folder_name("app")
    end

    def test_placeholder_identifiers_are_identifiers_fledge_takes
      assert_equal "com.example.sample-game", Fuse.placeholder_identifier("sample_game")
      assert_equal "com.example.Sample-Game-2", Fuse.placeholder_identifier("--Sample Game! 2--")
      assert_equal "com.example.lotagame", Fuse.placeholder_identifier("ドット")
      assert_equal 112, Fuse.placeholder_identifier("a" * 200).length
    end

    def test_a_platform_is_named_as_lota_names_its_gem
      assert_equal "arm64-darwin", Fuse.platform_name("arm64-darwin-24")
      assert_equal "x86_64-linux-gnu", Fuse.platform_name("x86_64-linux")
      assert_equal "aarch64-linux-gnu", Fuse.platform_name("aarch64-linux-gnu")
      assert_equal "x64-mingw-ucrt", Fuse.platform_name("x64-mingw-ucrt")
      assert_nil Fuse.platform_name("x86_64-linux-musl")
      assert_nil Fuse.platform_name("x86_64-darwin-24")
      assert_equal Gem::Platform.local.to_s, Fuse.this_platform
    end

    def test_a_platform_lota_has_no_gem_for_is_refused
      %w[x86_64-darwin x86_64-linux-musl x86-mingw32].each do |name|
        error = assert_raises(Fuse::Error) { fuse(platform: name).call }

        assert_includes error.message, "Lota has no gem for #{name}"
      end
      refute_path_exists @log
    end

    # RubyGems keeps each gem file it installs in the cache folder of the
    # folder it installed it in, which is where a build takes Lota's from.
    def test_the_installed_gem_comes_from_rubygems_cache
      with_gem_path do |home|
        error = assert_raises(Fuse::Error) { fuse(gem_file: nil).call }
        assert_includes error.message, "found no installed lota-#{Lota::VERSION} gem for arm64-darwin"

        cached = File.join(home, "cache", "lota-#{Lota::VERSION}-arm64-darwin.gem")
        lota_gem(cached, "the installed gem")
        File.write(File.join(home, "cache", "lota-#{Lota::VERSION}-x64-mingw-ucrt.gem"), "another platform's")

        assert_equal cached, Fuse.installed_gem("arm64-darwin-24")
        capture_io { fuse(gem_file: nil).call }

        assert_equal "the installed gem", marker(project("vendor", "cache", "lota-#{Lota::VERSION}-arm64-darwin.gem"))
      end
    end

    def with_gem_path
      home = File.join(@root, "gems")
      previous = { "GEM_HOME" => Gem.dir, "GEM_PATH" => Gem.path.join(File::PATH_SEPARATOR) }
      Gem.paths = { "GEM_HOME" => home, "GEM_PATH" => home }
      yield home
    ensure
      Gem.paths = previous if previous
    end

    # The app's notices come from the Lota gem it ships, and name where
    # Fledge puts that gem: in the runtime's gem folder for this Ruby's ABI.
    def test_the_project_holds_the_notices_of_the_lota_gem_it_ships
      capture_io { fuse.call }

      notices = read("NOTICES.txt")
      gem = "lib/ruby/gems/#{RbConfig::CONFIG['ruby_version']}/gems/lota-#{Lota::VERSION}-arm64-darwin"
      assert notices.start_with?("Notices for Lota #{Lota::VERSION} and the libraries it ships\n\n" \
        "This app is for arm64-darwin. This file lists Lota and the libraries in Lota's gem for arm64-darwin, with")
      assert_includes notices, "Lota #{Lota::VERSION}\n  Copyright 2026 setdef <kerrick@setdef.com>\n" \
        "  License: AGPL-3.0-or-later, the GNU Affero General Public License, version 3 or any later version\n"
      assert_includes notices, "  In this app: #{gem}\n"
      assert_includes notices, "Compiled into Lota's extension, #{gem}/lib/lota/native.bundle:\n\nLÖVE 12.0\n"
      assert_includes notices, "  Source: #{gem}/sources/openal-soft-1.24.3.tar.bz2\n"
      assert_includes notices, "\n==== LGPL-2.0-or-later ====\n"
    end

    # On Windows Fledge's runtime keeps its gems in its ruby folder.
    def test_a_windows_apps_notices_name_the_gem_in_the_runtimes_ruby_folder
      gem = lota_gem(File.join(@root, "lota-#{Lota::VERSION}-x64-mingw-ucrt.gem"), "Windows", platform: "x64-mingw-ucrt")

      capture_io { fuse(platform: "x64-mingw-ucrt", gem_file: gem).call }

      assert_includes read("NOTICES.txt"), "  In this app: ruby\\lib\\ruby\\gems\\#{RbConfig::CONFIG['ruby_version']}\\gems\\" \
        "lota-#{Lota::VERSION}-x64-mingw-ucrt\n"
    end

    # A Lota gem without the manifest, such as the one that developers
    # install, can't give an app its notices.
    def test_a_lota_gem_without_its_notices_is_refused_before_the_build
      lota_gem(@gem, "an older Lota", manifest: false)

      error = assert_raises(Fuse::Error) { capture_io { fuse.call } }

      assert_equal "the app's NOTICES.txt comes from the Lota gem it ships, and lota-#{Lota::VERSION}-arm64-darwin.gem can't give it: " \
        "the gem has no notices.json. Build with a library gem that has its notices.", error.message
      refute_includes File.read(@log), "fledge build"
    end

    def test_a_failed_install_of_fledge_says_what_to_do
      fake("bundle", <<~'RUBY')
        log "bundle #{ARGV.join(' ')}"
        exit ARGV.first != "install"
      RUBY

      error = assert_raises(Fuse::Error) { capture_io { fuse.call } }

      assert_equal "Installing Fledge failed (bundle install in #{tools}). Bundler says above why. When it couldn't reach " \
        "https://rubygems.org, check this computer's network, then build again. When it found mismatched checksums, the file " \
        "isn't the one Fledge published, so don't turn the check off.", error.message
    end

    # bundle exec names Bundler's setup in RUBYOPT by its full path, and a
    # Bundler command that loads it sets up the Gemfile it names before it
    # can lock or install it.
    def test_the_bundle_a_build_runs_in_stays_out_of_bundlers_commands
      fake("bundle", <<~'RUBY')
        log "bundle #{ARGV.first} with RUBYOPT=#{ENV['RUBYOPT']}"
      RUBY
      previous = ENV.fetch("RUBYOPT", nil)
      ENV["RUBYOPT"] = "-W0 -r/gems/bundler-4.0.22/lib/bundler/setup -rbundler/setup"

      capture_io { fuse.call }

      assert_equal ["bundle lock with RUBYOPT=-W0\n", "bundle install with RUBYOPT=-W0\n", "bundle exec with RUBYOPT=-W0\n"],
        File.read(@log).lines
    ensure
      ENV["RUBYOPT"] = previous
    end

    def test_a_failed_lock_says_bundler_needs_the_gem_servers
      fake("bundle", <<~'RUBY')
        log "bundle #{ARGV.join(' ')}"
        exit ARGV.first != "lock"
      RUBY

      error = assert_raises(Fuse::Error) { fuse.call }

      assert_equal "Locking the project's gems failed (bundle lock --add-checksums in #{project}). Bundler says above why. It " \
        "asks the gem servers the Gemfile names for each gem's checksum, which needs the network.", error.message
    end

    def test_a_failed_fledge_build_is_reported
      fake("fledge", "exit 4")

      error = assert_raises(Fuse::Error) { capture_io { fuse.call } }

      assert_equal "fledge build failed (exit status 4).", error.message
    end

    # The bundle command is run by whichever Bundler RubyGems picks, and a
    # Ruby that cannot find one says so.
    def test_a_ruby_with_no_bundler_is_refused
      previous = ENV.fetch("RUBYOPT", nil)
      ENV["RUBYOPT"] = "-rlota-has-no-such-library"

      error = assert_raises(Fuse::Error) do
        capture_io { fuse(bundle: nil).call }
      end

      assert_includes error.message, "found no Bundler for #{RbConfig.ruby}"
    ensure
      ENV["RUBYOPT"] = previous
    end

    # Bundler's setup alone in RUBYOPT leaves the tools none at all.
    def test_a_rubyopt_of_bundlers_setup_alone_is_taken_away
      fake("bundle", <<~'RUBY')
        log "RUBYOPT=#{ENV['RUBYOPT'].inspect}"
      RUBY
      previous = ENV.fetch("RUBYOPT", nil)
      ENV["RUBYOPT"] = "-rbundler/setup"

      capture_io { fuse.call }

      assert_equal ["RUBYOPT=nil\n"] * 3, File.read(@log).lines
    ensure
      ENV["RUBYOPT"] = previous
    end

    def test_a_game_is_named_by_a_symbol_and_titled_with_its_window_off
      settings = Lota::Settings.new
      settings.identity = :SampleGame
      settings.window = false
      settings.title = "Cards"

      assert_equal "SampleGame", Fuse.identity(settings, "sample.game")
      assert_equal "Cards", Fuse.app_name(settings, "sample.game")
    end

    # RubyGems picks the Bundler that a program runs by the BUNDLED WITH line
    # of the lockfile in the working directory (Gem::BundlerVersionFinder). So
    # a second Bundler is the one that a Ruby started in a folder whose
    # lockfile names it picks, and a build started there runs this Ruby's.
    def test_a_build_runs_this_rubys_bundler_whatever_folder_it_starts_in
      gems = other_bundler("1.0.0")
      elsewhere = File.join(@root, "elsewhere")
      FileUtils.mkdir_p(elsewhere)
      File.write(File.join(elsewhere, "Gemfile"), "")
      File.write(File.join(elsewhere, "Gemfile.lock"), "GEM\n  specs:\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n\nBUNDLED WITH\n   1.0.0\n")
      picked = ours = nil
      with_env("GEM_PATH" => [gems, *Gem.path].join(File::PATH_SEPARATOR), **ENV.keys.grep(/\ABUNDLER?_|\ARUBYOPT\z/).to_h { |key| [key, nil] }) do
        Dir.chdir(elsewhere) do
          picked = IO.popen([RbConfig.ruby, "-e", Fuse::BUNDLER_PATH], &:read)
          ours = fuse.__send__(:bundler)
        end
      end

      assert picked.end_with?("bundler-1.0.0/exe/bundle"), picked
      assert_equal RbConfig.ruby, ours.first
      refute_includes ours.last, "bundler-1.0.0"
    end

    # Installs a Bundler of +version+ in a gem folder of its own, and returns
    # the folder.
    def other_bundler(version)
      gems = File.join(@root, "gems")
      folder = File.join(gems, "gems", "bundler-#{version}")
      FileUtils.mkdir_p([File.join(folder, "exe"), File.join(gems, "specifications")])
      File.write(File.join(folder, "exe", "bundle"), "")
      spec = Gem::Specification.new("bundler", version) do |gem|
        gem.summary = "A Bundler that stands in for another in Lota::Fuse's tests"
        gem.authors = ["Lota's tests"]
        gem.bindir = "exe"
        gem.executables = ["bundle"]
        gem.files = ["exe/bundle"]
      end
      File.write(File.join(gems, "specifications", "bundler-#{version}.gemspec"), spec.to_ruby)
      gems
    end

    def with_env(variables)
      previous = variables.to_h { |name, _| [name, ENV.fetch(name, nil)] }
      ENV.update(variables)
      yield
    ensure
      ENV.update(previous)
    end
  end
end
