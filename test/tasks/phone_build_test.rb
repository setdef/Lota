# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../quiet_stderr"
require_relative "../../ext/lota/phone/build"
require "stringio"

# Lota::PhoneBuild, which a phone's extconf.rb runs to find or build what
# links Lota's extension. mkmf's functions, CMake, and the linking of files
# are stand-ins here, so these tests show what Lota asks of them, and the
# releases are files in a folder.
class PhoneBuildTest < Minitest::Test
  include QuietStderr
  include TreeHelper

  Failure = Lota::PhoneBuild::Failure
  IOS = "ios-arm64-simulator"
  ANDROID = "android-x86_64"
  LINK = ["/deps/libSDL3.a", "/deps/libz.a", "-lc++", "", "-Wl,-framework,UIKit"].freeze

  # A phone build in the folder +root+, with what it asked of its
  # stand-ins: the options of `build.lota` it was given, the programs on
  # PATH, the commands it ran, and the links it made.
  class Session
    attr_reader :root, :ext, :work, :env, :out, :ran, :linked
    attr_accessor :programs, :failing

    def initialize(root)
      @root = root
      @ext = File.join(root, "ext/lota")
      @work = File.join(root, "work")
      FileUtils.mkdir_p([@ext, @work, File.join(root, "include")])
      File.write(File.join(@ext, "CMakeLists.txt"), "project(lota)\n")
      File.write(File.join(root, "include/ruby.h"), "")
      @env = { "CMAKE_TOOLCHAIN_FILE" => "/toolchain.cmake", "XDG_CACHE_HOME" => File.join(root, "xdg") }
      @programs = { "cmake" => "/bin/cmake" }
      @failing = nil
      @out = StringIO.new
      @ran = []
      @linked = []
    end

    def ruby
      { "ruby_version" => "4.1.0", "rubyhdrdir" => "#{root}/include", "rubyarchhdrdir" => "#{root}/include" }
    end

    def build(target, options, **)
      phone = target.start_with?("ios") ? Lota::PhoneBuild::Ios : Lota::PhoneBuild::Android
      given = (phone == Lota::PhoneBuild::Ios) ? { link: -> (from, to) { linked << [from, to] } } : {}
      phone.new(target, ext:, config: -> (name, default) { options.fetch(name, default) },
        find: -> (program) { programs[program] }, dir: work, ruby:, env:, out:,
        run: method(:run), **given, **)
    end

    # Stands in for CMake: writes phone_link.txt as a build does.
    def run(*command)
      ran << command
      step = command.include?("--build") ? :build : :configure
      return false if failing == step

      File.write(File.join(FileUtils.mkdir_p("#{work}/lota-build").first, "phone_link.txt"), "#{LINK.join("\n")}\n") if
        step == :build
      true
    end

    # A clone of Lota with LÖVE's sources.
    def clone
      File.join(root, "clone").tap do |clone|
        FileUtils.mkdir_p("#{clone}/vendor/love/src/common")
        File.write("#{clone}/vendor/love/src/common/Object.h", "")
      end
    end

    # A release's mirror of the engine for +target+, and, with +extension+,
    # of the extension built for that Ruby. Returns the options that fetch
    # from it, and the pin.
    def release(target, extension: nil)
      mirror = "#{root}/mirror"
      manifest = JSON.generate("target" => target, "engine_digest" => Lota::PhoneEngine.digest(ext))
      engine = Lota::PhoneEngine.asset(target)
      files = { engine => Lota::PhoneEngine.pack("#{mirror}/#{engine}", { "manifest.json" => manifest }) }
      if extension
        File.write("#{root}/liblota_native.a", "!<arch>\n")
        path = Lota::PhoneExtension.pack(into: mirror, target:, archive: "#{root}/liblota_native.a",
          link: ["/built/engine/lib/libSDL3.a", "-lc++"], engine: "/built/engine", ext:,
          headers: Lota::PhoneExtension::Headers.of(ruby).with(ruby_version: extension), fledge: "v0.14.0", version: "1.2.3")
        files[File.basename(path)] = Digest::SHA256.file(path).hexdigest
      end
      pin = "release v1.2.3\n#{files.map { |name, sha256| "#{sha256}  #{name}\n" }.join}"
      [{ "lota-engine-url" => "file://#{mirror}/", "lota-engine-cache" => "#{root}/cache" }, pin]
    end

    # Where the engine or extension that +pin+ names for +asset+ is unpacked.
    def unpacked(pin, asset, target, cache: "#{root}/cache")
      File.join(cache, pin[/^(\h+)  #{Regexp.escape(asset)}$/, 1], target)
    end
  end

  def session
    in_tree { |root| yield Session.new(root) }
  end

  def test_an_ios_build_from_a_clone_configures_cmake_for_the_slice_and_builds_the_extension
    session do |phone|
      clone = phone.clone
      options = { "lota-source" => clone, "lota-sdl3" => "#{phone.root}/sdl3", "rice-dir" => "#{phone.root}/rice" }
      link = phone.build(IOS, options).link

      build = "#{phone.work}/lota-build"
      configure = [
        "/bin/cmake",
        "-S",
        phone.ext,
        "-B",
        build,
        "-DCMAKE_BUILD_TYPE=Release",
        "-DENGINE_SOURCE_DIR:PATH=#{clone}/vendor/love",
        "-DENGINE_DEPS_DIR:PATH=#{clone}/vendor/love-apple-dependencies",
        "-DLOTA_IOS_SDL3_DIR:PATH=#{phone.root}/sdl3/#{IOS}",
        "-DRICE_DIR:PATH=#{phone.root}/rice",
        "-DLOTA_RUBY_INCLUDE_DIRS=#{phone.root}/include",
        "-DLOTA_NATIVE_TEST=OFF",
        "-DLOTA_SANITIZE=OFF",
      ]
      assert_equal [configure, ["/bin/cmake", "--build", build, "--target", "lota_native"]], phone.ran
      assert_equal "1", phone.env["ZERO_AR_DATE"]
      assert_equal "native_ios.c", link.source
      assert_equal ["-lc++", "-Wl,-framework,UIKit"], link.flags
      # SDL3 stays where it is, for Fledge to share with the host; every
      # other archive is linked from the folder the extension builds in.
      own = ["#{build}/lib/lota/liblota_native.a", "#{build}/engine/liblota_engine.a", "/deps/libz.a"]
      links = own.each_with_index.map { |from, index| "#{phone.work}/lota-libraries/#{index}/#{File.basename(from)}" }
      assert_equal own.zip(links), phone.linked
      assert_equal links + ["/deps/libSDL3.a"], link.archives
      links.each { |path| assert_path_exists File.dirname(path) }
    end
  end

  def test_an_android_build_from_a_clone_takes_sdl3_from_the_dependencies_and_links_where_they_are
    session do |phone|
      clone = phone.clone
      options = { "lota-source" => clone, "lota-android-deps" => "#{phone.root}/deps", "rice-dir" => "rice" }
      link = phone.build(ANDROID, options).link

      build = "#{phone.work}/lota-build"
      given = [
        "-DCMAKE_BUILD_TYPE=Release",
        "-DENGINE_SOURCE_DIR:PATH=#{clone}/vendor/love",
        "-DLOTA_ANDROID_SDL3_DIR:PATH=#{phone.root}/deps/x86_64",
        "-DLOTA_ANDROID_DEPS_DIR:PATH=#{phone.root}/deps/x86_64",
        "-DRICE_DIR:PATH=#{phone.work}/rice",
      ]
      assert_equal given, phone.ran.first[5..9]
      refute phone.env.key?("ZERO_AR_DATE")
      assert_equal "native_android.c", link.source
      built = ["#{build}/lib/lota/liblota_native.a", "#{build}/engine/liblota_engine.a"]
      assert_equal built + ["/deps/libSDL3.a", "/deps/libz.a"], link.archives
      assert_empty phone.linked

      phone.ran.clear
      phone.build(ANDROID, options.merge("lota-sdl3" => "#{phone.root}/other")).link

      assert_includes phone.ran.first, "-DLOTA_ANDROID_SDL3_DIR:PATH=#{phone.root}/other/x86_64"
      assert_includes phone.ran.first, "-DLOTA_ANDROID_DEPS_DIR:PATH=#{phone.root}/deps/x86_64"
    end
  end

  def test_cmake_builds_with_ninja_where_it_is_on_path
    session do |phone|
      options = { "lota-source" => phone.clone, "lota-android-deps" => "deps", "rice-dir" => "rice" }
      phone.build(ANDROID, options).link
      refute_includes phone.ran.first, "Ninja"

      phone.ran.clear
      phone.programs["ninja"] = "/bin/ninja"
      phone.build(ANDROID, options).link

      assert_equal %w[-G Ninja], phone.ran.first[5, 2]
    end
  end

  def test_a_pinned_extension_is_linked_with_the_pinned_engine_and_nothing_is_compiled
    session do |phone|
      options, pin = phone.release(ANDROID, extension: "4.1.0")

      link = phone.build(ANDROID, options, pin:).link

      engine = phone.unpacked(pin, Lota::PhoneEngine.asset(ANDROID), ANDROID)
      extension = phone.unpacked(pin, Lota::PhoneExtension.asset(ANDROID), ANDROID)
      assert_equal ["#{extension}/lib/liblota_native.a", "#{engine}/lib/liblota_engine.a", "#{engine}/lib/libSDL3.a"],
        link.archives
      assert_equal ["-lc++"], link.flags
      assert_empty phone.ran
      assert_includes phone.out.string, "Lota's engine for #{ANDROID}: #{engine}"
    end
  end

  def test_an_engine_that_comes_with_no_extension_has_one_compiled_against_it
    session do |phone|
      options, pin = phone.release(IOS)
      options = options.except("lota-engine-cache").merge("rice-dir" => "rice")

      phone.build(IOS, options, pin:).link

      engine = phone.unpacked(pin, Lota::PhoneEngine.asset(IOS), IOS, cache: "#{phone.root}/xdg/lota/phone-engine")
      assert_includes phone.ran.first, "-DLOTA_ENGINE_DIR:PATH=#{engine}"
      assert(phone.ran.first.none? { |argument| argument.start_with?("-DENGINE_SOURCE_DIR") })
      assert_equal "#{engine}/lib/liblota_engine.a", phone.linked[1].first
    end
  end

  def test_an_extension_for_another_ruby_is_refused_without_rice_and_replaced_with_it
    session do |phone|
      options, pin = phone.release(ANDROID, extension: "4.0.0")

      assert_raises(Lota::PhoneExtension::OtherRuby) { phone.build(ANDROID, options, pin:).link }
      assert_empty phone.ran

      phone.build(ANDROID, options.merge("rice-dir" => "rice"), pin:).link

      assert_equal 2, phone.ran.size
    end
  end

  # CI's build of the extension a release publishes, whatever the gem pins.
  def test_keeping_the_extension_compiles_it_and_packs_it_as_a_release_publishes_it
    session do |phone|
      options, pin = phone.release(ANDROID, extension: "4.1.0")
      options = options.merge("rice-dir" => "rice", "lota-extension-out" => "kept", "lota-extension-fledge" => "v0.14.0")
      FileUtils.mkdir_p("#{phone.work}/lota-build/lib/lota")
      File.binwrite("#{phone.work}/lota-build/lib/lota/liblota_native.a", "compiled")

      phone.build(ANDROID, options, pin:).link

      assert_equal 2, phone.ran.size
      bundle = "#{phone.work}/kept/#{Lota::PhoneExtension.asset(ANDROID)}"
      assert_includes phone.out.string, "Lota's extension for #{ANDROID}, kept: #{bundle}\n"
      Zlib::GzipReader.open(bundle) { |gzip| Lota::PhoneEngine::Tar.extract(gzip, "#{phone.root}/out") }
      assert_equal "compiled", File.binread("#{phone.root}/out/lib/liblota_native.a")
      assert_equal "#{LINK.reject(&:empty?).join("\n")}\n", File.read("#{phone.root}/out/link.txt")
      manifest = JSON.parse(File.read("#{phone.root}/out/manifest.json"))
      recorded = [
        ANDROID,
        "v0.14.0",
        Lota::VERSION,
        "4.1.0",
        Lota::PhoneExtension.digest(phone.ext),
        Lota::PhoneExtension::Headers.of(phone.ruby).digest,
      ]
      assert_equal recorded,
        manifest.values_at("target", "fledge", "lota", "ruby_version", "extension_digest", "ruby_headers_digest")
    end
  end

  def test_keeping_the_extension_needs_the_fledge_tag_and_a_prebuilt_engine
    session do |phone|
      error = assert_raises(Failure) { phone.build(IOS, { "lota-extension-out" => "kept" }, pin: "").link }
      assert_equal "--with-lota-extension-out needs --with-lota-extension-fledge=TAG, the tag of the Fledge " \
        "running the build", error.message

      options = from_clone(phone).merge("lota-extension-out" => "kept", "lota-extension-fledge" => "v0.14.0")
      error = assert_raises(Failure) { phone.build(IOS, options).link }

      assert_equal "--with-lota-extension-out keeps an extension built against a prebuilt engine, not one from source",
        error.message
      refute_path_exists "#{phone.work}/kept"
    end
  end

  def test_a_build_from_a_clone_says_what_it_lacks
    session do |phone|
      assert_refused(phone, IOS, { "lota-source" => "bare" },
        "#{phone.work}/bare has no vendor/love; run git submodule update --init there")
      assert_refused(phone, IOS, { "lota-source" => phone.clone },
        "Lota's iOS build from source needs --with-lota-sdl3=DIR, from rake ios:sdl3")
      assert_refused(phone, ANDROID, { "lota-source" => phone.clone },
        "Lota's Android build from source needs --with-lota-android-deps=DIR, from rake android:deps")
    end
  end

  def test_compiling_says_what_it_lacks
    session do |phone|
      options = { "lota-source" => phone.clone, "lota-android-deps" => "deps" }
      assert_refused(phone, ANDROID, options, "Lota's Android build needs --with-rice-dir=DIR, the rice gem's directory")

      options["rice-dir"] = "rice"
      phone.env.delete("CMAKE_TOOLCHAIN_FILE")
      assert_refused(phone, ANDROID, options,
        "Lota's Android build needs CMAKE_TOOLCHAIN_FILE, which fledge android project sets")
      assert_refused(phone, IOS, options.merge("lota-sdl3" => "sdl3"),
        "Lota's iOS build needs CMAKE_TOOLCHAIN_FILE, which fledge ios project sets")

      phone.env["CMAKE_TOOLCHAIN_FILE"] = "/toolchain.cmake"
      phone.programs.delete("cmake")
      assert_refused(phone, ANDROID, options, "Lota's extension builds with CMake, which is not on PATH.")
      assert_empty phone.ran
    end
  end

  def test_a_cmake_that_fails_stops_the_build
    session do |phone|
      options = { "lota-source" => phone.clone, "lota-android-deps" => "deps", "rice-dir" => "rice" }
      phone.failing = :configure
      assert_refused(phone, ANDROID, options, "CMake could not configure Lota for #{ANDROID} (its output is above).")
      assert_equal 1, phone.ran.size

      phone.failing = :build
      assert_refused(phone, ANDROID, options, "CMake could not build Lota for #{ANDROID}.")
    end
  end

  private def from_clone(phone)
    { "lota-source" => phone.clone, "lota-sdl3" => "sdl3", "rice-dir" => "rice" }
  end

  private def assert_refused(phone, target, options, message)
    error = assert_raises(Failure) { phone.build(target, options).link }
    assert_equal message, error.message
  end
end
