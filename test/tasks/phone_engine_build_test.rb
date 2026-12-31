# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/phone_engine"
require "stringio"
require "zlib"

# PhoneEngineBuild builds a phone's engine as `fledge build` would and
# packs it. What it configures and packs is checked here; the build itself
# runs where the SDKs are, in CI's phone engine jobs.
class PhoneEngineBuildTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  # The folders a build is given, absolute as File.expand_path makes them
  # here: on Windows, a path from the root gains the current drive.
  REPO, NDK, SDL, DEPS = %w[/repo /ndk /sdl /deps].map { |path| File.expand_path(path) }

  def build(target, **) = PhoneEngineBuild.new(target, repository: REPO, ndk: NDK, out: StringIO.new, **)

  # Fledge aims each target at its runtime's triple (its
  # lib/fledge/mobile_extensions.rb): iOS 15 for a slice, API 34 for an ABI.
  def test_each_target_is_the_triple_fledge_builds_its_runtime_for
    assert_equal "arm64-apple-ios15.0", build("ios-arm64").triple
    assert_equal "arm64-apple-ios15.0-simulator", build("ios-arm64-simulator").triple
    assert_equal "aarch64-linux-android34", build("android-arm64-v8a").triple
    assert_equal "x86_64-linux-android34", build("android-x86_64").triple
  end

  # The text of Fledge's toolchain files (its
  # lib/fledge/mobile_extensions/cmake.rb), past its header comment.
  def test_the_toolchain_file_sets_what_fledges_does
    ios = build("ios-arm64-simulator").toolchain(sysroot: "/sdk/iPhoneSimulator.sdk", cc: "/x/clang", cxx: "/x/clang++")

    assert_includes ios, <<~CMAKE
      set(CMAKE_SYSTEM_NAME iOS)
      set(CMAKE_OSX_SYSROOT "/sdk/iPhoneSimulator.sdk")
      set(CMAKE_OSX_ARCHITECTURES arm64)
      set(CMAKE_OSX_DEPLOYMENT_TARGET 15.0)
      set(CMAKE_C_COMPILER "/x/clang")
      set(CMAKE_CXX_COMPILER "/x/clang++")
      set(CMAKE_OBJC_COMPILER "/x/clang")
      set(CMAKE_OBJCXX_COMPILER "/x/clang++")
    CMAKE
    assert_includes build("android-arm64-v8a").toolchain, <<~CMAKE
      set(ANDROID_ABI arm64-v8a)
      set(ANDROID_PLATFORM android-34)
      if(NOT DEFINED ANDROID_STL)
        set(ANDROID_STL c++_shared)
      endif()
      include("#{NDK}/build/cmake/android.toolchain.cmake")
    CMAKE
  end

  # What phone/ios.rb and phone/android.rb pass CMake, with the extension
  # left out.
  def test_it_configures_the_engine_as_the_phone_extconf_does_without_the_extension
    ios = build("ios-arm64", ios_sdl3: SDL).options
    android = build("android-x86_64", android_deps: DEPS).options

    [ios, android].each do |options|
      assert_includes options, "-DCMAKE_BUILD_TYPE=Release"
      assert_includes options, "-DENGINE_SOURCE_DIR:PATH=#{REPO}/vendor/love"
      assert_includes options, "-DLOTA_EXTENSION=OFF"
      assert_includes options, "-DLOTA_SANITIZE=OFF"
    end
    assert_includes ios, "-DENGINE_DEPS_DIR:PATH=#{REPO}/vendor/love-apple-dependencies"
    assert_includes ios, "-DLOTA_IOS_SDL3_DIR:PATH=#{SDL}/ios-arm64"
    assert_includes android, "-DLOTA_ANDROID_DEPS_DIR:PATH=#{DEPS}/x86_64"
    assert_includes android, "-DLOTA_ANDROID_SDL3_DIR:PATH=#{DEPS}/x86_64"
    refute(ios.any? { |option| option.include?("RICE") })
  end

  def test_the_extconfs_pass_the_same_engine_options
    extconfs = File.read(File.join(ROOT, "ext/lota/phone/build.rb"))

    %w[-DCMAKE_BUILD_TYPE=Release -DENGINE_SOURCE_DIR:PATH -DLOTA_NATIVE_TEST=OFF -DLOTA_SANITIZE=OFF].each do |option|
      assert_includes extconfs, option
    end
  end

  def test_sections_reads_engine_interface_txt
    text = "[includes]\n/a\n/a/b\n[definitions]\nHAS_SOCKLEN_T\n[options]\n\n"

    assert_equal({ "includes" => ["/a", "/a/b"], "definitions" => ["HAS_SOCKLEN_T"], "options" => [] },
      PhoneEngineBuild.sections(text))
  end

  def test_a_folder_inside_an_earlier_one_shares_its_copy
    layout = PhoneEngineBuild.include_layout(%w[/b/patched /love/src /love/src/libraries /love/src/modules /deps /deps])

    assert_equal({
"/b/patched" => "0",
"/love/src" => "1",
"/love/src/libraries" => "1/libraries",
"/love/src/modules" => "1/modules",
"/deps" => "2",
}, layout)
  end

  def test_relink_carries_each_archive_and_each_shared_library_a_flag_finds
    in_tree do |root|
      write(root, "deps/lib/libopenal.so", "elf")
      write(root, "sdl/lib/libSDL3.so", "elf")
      link = "#{root}/deps/lib/libz.a\n-L#{root}/deps/lib\n-lopenal\n-L#{root}/sdl/lib\n-lSDL3\n-landroid\n-lstdc++\n-Wl,-z,max-page-size=16384\n"

      libraries, flags = PhoneEngineBuild.relink(link)

      assert_equal ["#{root}/deps/lib/libz.a", "#{root}/deps/lib/libopenal.so", "#{root}/sdl/lib/libSDL3.so"], libraries
      assert_equal %w[-L${LOTA_ENGINE_LIB} -lopenal -lSDL3 -landroid -lstdc++ -Wl,-z,max-page-size=16384], flags
    end
  end

  def test_engine_cmake_names_only_the_bundles_own_paths
    text = PhoneEngineBuild.engine_cmake(includes: %w[include/0 include/1/libraries], definitions: %w[HAS_SOCKLEN_T],
      options: [], archives: %w[lib/libz.a], flags: %w[-L${LOTA_ENGINE_LIB} -lopenal -Wl,-framework,UIKit])

    assert_includes text, 'IMPORTED_LOCATION "${CMAKE_CURRENT_LIST_DIR}/lib/liblota_engine.a"'
    assert_includes text,
      'INTERFACE_INCLUDE_DIRECTORIES "${CMAKE_CURRENT_LIST_DIR}/include/0;${CMAKE_CURRENT_LIST_DIR}/include/1/libraries"'
    assert_includes text, 'INTERFACE_COMPILE_DEFINITIONS "HAS_SOCKLEN_T"'
    assert_includes text, "${CMAKE_CURRENT_LIST_DIR}/lib/libz.a;-L${CMAKE_CURRENT_LIST_DIR}/lib;-lopenal;" \
      "-Wl,-framework,UIKit"
  end

  def test_files_carries_the_engine_its_headers_its_libraries_and_a_manifest
    in_tree do |root|
      write(root, "build/engine/liblota_engine.a", "engine")
      write(root, "love/src/common/Object.h", "h")
      write(root, "love/src/common/Object.cpp", "cpp")
      write(root, "love/src/libraries/glm/glm.inl", "inl")
      write(root, "deps/lib/libz.a", "z")
      write(root, "deps/lib/libopenal.so", "so")
      interface = "[includes]\n#{root}/love/src\n#{root}/love/src/libraries\n[definitions]\nHAS_SOCKLEN_T\n[options]\n"
      link = "#{root}/deps/lib/libz.a\n-L#{root}/deps/lib\n-lopenal\n-llog\n"

      files = build("android-x86_64").files(build: "#{root}/build", interface:, link:, digest: "d" * 64,
        love: "c" * 40, toolchain_version: "NDK 30.0.16248370")

      assert_equal %w[
        engine.cmake
        include/0/common/Object.h
        include/0/libraries/glm/glm.inl
        lib/liblota_engine.a
        lib/libopenal.so
        lib/libz.a
        manifest.json
], files.keys.sort
      manifest = JSON.parse(files.fetch("manifest.json").text)

      assert_equal ["android-x86_64", Lota::VERSION, "d" * 64, "c" * 40],
        manifest.values_at("target", "lota", "engine_digest", "love")
      assert_includes files.fetch("engine.cmake").text, "${CMAKE_CURRENT_LIST_DIR}/include/0/libraries"
    end
  end

  def test_a_bundle_is_the_same_bytes_each_time_and_fetch_unpacks_it
    in_tree do |root|
      write(root, "engine.a", "engine")
      files = {
"lib/liblota_engine.a" => File.join(root, "engine.a"),
"manifest.json" => PhoneEngineBuild::Contents.new(text: "{}\n"),
}

      first = PhoneEngineBuild.write(File.join(root, "one/bundle.tar.gz"), files)
      second = PhoneEngineBuild.write(File.join(root, "two/bundle.tar.gz"), files)

      assert_equal first, second
      # gzip's MTIME, bytes 4 to 7 (RFC 1952, 2.3), fixed rather than now.
      assert_equal 1, File.binread(File.join(root, "one/bundle.tar.gz"))[4, 4].unpack1("V")
      Zlib::GzipReader.open(File.join(root, "one/bundle.tar.gz")) do |gzip|
        Lota::PhoneEngine::Tar.extract(gzip, File.join(root, "out"))
      end
      assert_equal "engine", File.read(File.join(root, "out/lib/liblota_engine.a"))
    end
  end

  Status = Struct.new(:success?)

  # What a build's programs are answered by, in place of Open3's methods:
  # each command and its environment, the answers of the commands that
  # +answers+ holds by their words, and a failure of each that holds
  # +failing+.
  class Programs
    attr_reader :built

    def initialize(answers, failing)
      @answers = answers
      @failing = failing
      @built = []
    end

    def popen2e(environment, *command, chdir:)
      @built << [environment, command, chdir]
      output = StringIO.new((1..50).map { |line| "output line #{line}\n" }.join)
      yield StringIO.new, output, Struct.new(:value).new(Status.new(!command.include?(@failing)))
    end

    def capture2e(*command)
      return ["no such thing\n", Status.new(false)] if command.include?(@failing)

      [@answers.fetch(command.join(" ")), Status.new(true)]
    end
  end

  XCODE = {
    "xcrun --sdk iphoneos --show-sdk-path" => "/sdk/iPhoneOS.sdk\n",
    "xcrun --sdk iphoneos --find clang" => "/x/clang\n",
    "xcrun --sdk iphoneos --find clang++" => "/x/clang++\n",
    "xcrun --sdk iphonesimulator --show-sdk-path" => "/sdk/iPhoneSimulator.sdk\n",
    "xcrun --sdk iphonesimulator --find clang" => "/x/sim/clang\n",
    "xcrun --sdk iphonesimulator --find clang++" => "/x/sim/clang++\n",
  }.freeze

  def running(answers = XCODE, failing: nil)
    programs = Programs.new(answers, failing)
    replacing(Open3, :popen2e, programs.method(:popen2e)) do
      replacing(Open3, :capture2e, programs.method(:capture2e)) { yield programs }
    end
  end

  def engine(root, target, ndk: nil, out: StringIO.new)
    PhoneEngineBuild.new(target, repository: root, ndk:, out:)
  end

  def test_an_ios_slice_is_configured_and_built_with_xcodes_sdk_in_an_empty_folder
    { "ios-arm64" => ["iPhoneOS.sdk", "/x/clang"], "ios-arm64-simulator" => ["iPhoneSimulator.sdk", "/x/sim/clang"] }
      .each do |target, (sdk, clang)|
        in_tree do |root|
          write(root, "tmp/phone-engine/#{target}/build/stale", "")
          out = StringIO.new
          running do |programs|
            build = engine(root, target, out:)

            assert_equal build.build_dir, build.build

            toolchain = File.join(root, "tmp/phone-engine/#{target}/toolchain.cmake")
            assert_includes File.read(toolchain), "set(CMAKE_OSX_SYSROOT \"/sdk/#{sdk}\")"
            assert_includes File.read(toolchain), "set(CMAKE_C_COMPILER \"#{clang}\")"
            assert_includes File.read(toolchain), "set(CMAKE_CXX_COMPILER \"#{clang}++\")"
            environment = { "CMAKE_TOOLCHAIN_FILE" => toolchain, "ZERO_AR_DATE" => "1" }
            configure = ["cmake", "-S", File.join(root, "ext/lota"), "-B", build.build_dir, "-G", "Ninja", *build.options]
            compile = ["cmake", "--build", build.build_dir, "--target", "lota_engine"]
            assert_equal [[environment, configure, root], [environment, compile, root]], programs.built
          end
          refute_path_exists File.join(root, "tmp/phone-engine/#{target}/build/stale")
          assert_includes File.read(File.join(root, "tmp/phone-engine/#{target}/build.log")), "$ cmake -S #{root}/ext/lota "
          assert_includes File.read(File.join(root, "tmp/phone-engine/#{target}/build.log")),
            "$ cmake --build #{root}/tmp/phone-engine/#{target}/build --target lota_engine\noutput line 1\n"
          assert_equal "✅ Built Lota's engine for #{target}: #{root}/tmp/phone-engine/#{target}/build\n", out.string
        end
      end
  end

  def test_an_android_abi_is_built_with_the_ndk_and_asks_no_xcode
    in_tree do |root|
      running({}) do |programs|
        engine(root, "android-x86_64", ndk: NDK).build

        assert_equal 2, programs.built.size
      end
      assert_includes File.read(File.join(root, "tmp/phone-engine/android-x86_64/toolchain.cmake")),
        "include(\"#{NDK}/build/cmake/android.toolchain.cmake\")"
    end
  end

  def test_a_step_that_fails_stops_the_build_with_the_end_of_its_log
    in_tree do |root|
      running({}, failing: "--build") do
        error = assert_raises(PhoneEngineBuild::Failure) { engine(root, "android-x86_64", ndk: NDK).build }

        log = "#{root}/tmp/phone-engine/android-x86_64/build.log"
        assert error.message.start_with?("cmake --build #{root}/tmp/phone-engine/android-x86_64/build failed; the " \
          "end of #{log}:\noutput line 11\n"), error.message
        assert error.message.end_with?("output line 50\n")
      end
    end
  end

  def test_a_program_that_answers_with_a_failure_stops_the_build_with_what_it_said
    in_tree do |root|
      running(failing: "--show-sdk-path") do
        error = assert_raises(PhoneEngineBuild::Failure) { engine(root, "ios-arm64").build }

        assert_equal "xcrun --sdk iphoneos --show-sdk-path failed: no such thing\n", error.message
      end
    end
  end

  def test_an_android_engine_needs_the_ndk_and_a_target_one_lota_builds
    error = assert_raises(PhoneEngineBuild::Failure) do
      PhoneEngineBuild.new("android-x86_64", ndk: nil).toolchain
    end
    assert_equal "Lota's Android engine needs the NDK: set ANDROID_NDK_ROOT", error.message
    assert_raises(PhoneEngineBuild::Failure) { PhoneEngineBuild.new("android-armeabi-v7a") }
  end

  # The build's folder after a build, under +root+: what CMake writes, the
  # libraries it links, and Lota's engine files.
  def built(root, target)
    work = "tmp/phone-engine/#{target}/build"
    write(root, "#{work}/engine/liblota_engine.a", "engine")
    write(root, "#{work}/engine_interface.txt", "[includes]\n#{root}/love/src\n[definitions]\n[options]\n")
    write(root, "#{work}/phone_link.txt", "#{root}/deps/lib/libz.a\n-llog\n")
    write(root, "deps/lib/libz.a", "z")
    write(root, "love/src/common/Object.h", "h")
    write(root, "ext/lota/CMakeLists.txt", "project(lota)\n")
  end

  # What stands in for PhoneNotices: a notice and a source archive, as it
  # writes into a project for Android.
  class Notices
    attr_reader :made, :fetched

    def initialize
      @made = []
    end

    def new(licensing:, phone:, root:)
      @made << [licensing, phone, root]
      self
    end

    def fetch = @fetched = true

    def write(project)
      FileUtils.mkdir_p(File.join(project, "sources"))
      File.write(File.join(project, "NOTICES.txt"), "notices")
      File.write(File.join(project, "sources/openal.tar.bz2"), "source")
    end
  end

  # Packs +target+'s build under +root+ with +answers+ and returns the
  # archive's path, the archive's files by their paths, and what stood in
  # for the notices.
  def packed(root, target, answers, ndk: nil, out: StringIO.new)
    built(root, target)
    notices = Notices.new
    archive = File.join(root, "out/bundle.tar.gz")
    sha256 = nil
    git = { "git -C #{root}/vendor/love rev-parse HEAD" => "#{'c' * 40}\n" }
    replacing(PhoneNotices, :new, notices.method(:new)) do
      replacing(Licensing, :load, -> (path) { "licenses of #{path}" }) do
        running(git.merge(answers)) { sha256 = engine(root, target, ndk:, out:).pack(archive) }
      end
    end
    assert_equal Digest::SHA256.file(archive).hexdigest, sha256
    into = File.join(root, "unpacked")
    Zlib::GzipReader.open(archive) { |gzip| Lota::PhoneEngine::Tar.extract(gzip, into) }
    files = Dir.glob("**/*", base: into).select { |file| File.file?(File.join(into, file)) }
    [archive, files.to_h { |file| [file, File.binread(File.join(into, file))] }, notices]
  end

  def test_an_android_bundle_holds_the_build_the_phones_notices_and_the_ndks_revision
    in_tree do |root|
      ndk = File.join(root, "ndk")
      write(ndk, "source.properties", "Pkg.Desc = Android NDK\nPkg.Revision = 30.0.16248370\n")
      out = StringIO.new

      archive, files, notices = packed(root, "android-x86_64", {}, ndk:, out:)

      assert_equal %w[
        NOTICES.txt
        engine.cmake
        include/0/common/Object.h
        lib/liblota_engine.a
        lib/libz.a
        manifest.json
        sources/openal.tar.bz2
      ], files.keys.sort
      assert_equal %w[engine notices], files.values_at("lib/liblota_engine.a", "NOTICES.txt")
      manifest = JSON.parse(files.fetch("manifest.json"))
      assert_equal ["NDK 30.0.16248370", "c" * 40, Lota::PhoneEngine.digest(File.join(root, "ext/lota"))],
        manifest.values_at("toolchain", "love", "engine_digest")
      assert_equal [["licenses of #{root}/ext/lota/licenses.rb", "Android", root]], notices.made
      assert notices.fetched
      assert_equal "✅ #{archive}: SHA-256 #{Digest::SHA256.file(archive).hexdigest}\n", out.string
    end
  end

  # An earlier packing's notices leave nothing in the next bundle.
  def test_an_ios_bundle_states_xcodes_version_and_holds_no_earlier_packings_notices
    in_tree do |root|
      write(root, "tmp/phone-engine/ios-arm64/notices/stale", "")

      _, files, notices = packed(root, "ios-arm64", { "xcodebuild -version" => "Xcode 27.3\nBuild version 27C47\n" })

      assert_equal "Xcode 27.3, Build version 27C47", JSON.parse(files.fetch("manifest.json")).fetch("toolchain")
      assert_equal "iOS", notices.made.dig(0, 1)
      refute_includes files.keys, "stale"
    end
  end

  def test_two_libraries_of_one_name_are_refused
    in_tree do |root|
      link = "#{root}/a/libz.a\n#{root}/b/libz.a\n"

      error = assert_raises(PhoneEngineBuild::Failure) do
        build("android-x86_64").files(build: root, interface: "", link:, digest: "", love: "", toolchain_version: "")
      end

      assert_equal "two libraries are named libz.a", error.message
    end
  end
end
