# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/android_build"
require_relative "../../tasks/windows_build"
require "stringio"

# AndroidBuild builds LÖVE's dependencies for each Android ABI with the
# NDK, from the release archives WindowsBuild builds. Its archives and
# options are checked here; the build itself runs where an NDK is, in the
# Android jobs that build an app.
class AndroidBuildTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  # The build's folders, absolute as File.expand_path makes them here: on
  # Windows, a path from the root gains the current drive.
  ROOT_DIR = File.expand_path("/r")
  NDK = File.expand_path("/ndk")

  def android_build(ndk: NDK) = AndroidBuild.new(root: ROOT_DIR, ndk:, repository: "/repo", out: StringIO.new)

  # The releases the Windows build takes, in its order, but for SDL, which
  # is the phones' release, built here rather than taken from Fledge.
  def test_the_archives_are_the_windows_builds_releases_with_the_phones_sdl
    expected = WindowsBuild::ARCHIVES.map { |archive| (archive.name == "SDL") ? IosBuild::SDL : archive }

    assert_includes AndroidBuild::ARCHIVES.map(&:name), "SDL"
    assert_equal expected.map { |archive| [archive.name, archive.directory, archive.url, archive.sha256] },
      AndroidBuild::ARCHIVES.map { |archive| [archive.name, archive.directory, archive.url, archive.sha256] }
    AndroidBuild::ARCHIVES.each do |archive|
      assert archive.path.start_with?("#{AndroidBuild::SOURCES}/#{archive.directory}.tar."), archive.path
    end
  end

  # Fledge's two ABIs, which its NDK toolchain files aim CMake at (its
  # doc/contributors/design/phone-projects.md, "CMake toolchain files"),
  # at Fledge's minimum API level, 34.
  def test_each_abi_is_built_with_the_ndks_toolchain_at_api_34
    AndroidBuild::ABIS.each do |abi|
      options = android_build.cmake_options(abi)

      assert_includes options, "-DCMAKE_TOOLCHAIN_FILE=#{NDK}/build/cmake/android.toolchain.cmake"
      assert_includes options, "-DANDROID_ABI=#{abi}"
      assert_includes options, "-DANDROID_PLATFORM=android-34"
      assert_includes options, "-DANDROID_STL=c++_static"
      assert_includes options, "-DCMAKE_INSTALL_PREFIX=#{ROOT_DIR}/#{abi}"
    end
    assert_equal %w[arm64-v8a x86_64], AndroidBuild::ABIS
  end

  # Autotools' --host for each ABI, the triple the NDK's compilers are
  # named for.
  def test_autotools_aims_at_the_abis_triple
    assert_equal "aarch64-linux-android", AndroidBuild.triple("arm64-v8a")
    assert_equal "x86_64-linux-android", AndroidBuild.triple("x86_64")
    assert_raises(KeyError) { AndroidBuild.triple("armeabi-v7a") }
  end

  # OpenAL Soft is a shared library apart, as LÖVE's Android build ships
  # libopenal.so, with the OpenSL ES backend Android has, and without Oboe,
  # which LÖVE's build takes from Gradle's prefab and Lota has no Gradle
  # step to take it from. Every other library is static.
  def test_openal_soft_is_shared_with_opensl_and_the_rest_static
    openal = android_build.options("OpenAL Soft")

    assert_includes openal, "-DLIBTYPE=SHARED"
    assert_includes openal, "-DALSOFT_REQUIRE_OPENSL=ON"
    assert_includes openal, "-DALSOFT_BACKEND_OBOE=OFF"
    %w[libogg libvorbis FreeType HarfBuzz].each do |name|
      assert_includes android_build.options(name), "-DBUILD_SHARED_LIBS=OFF", name
    end
  end

  # SDL's Java finds libSDL3.so by name and registers its methods from that
  # library's JNI_OnLoad, so SDL is shared, and its Java, which the Gradle
  # project compiles, is no part of this build.
  def test_sdl_is_shared_without_its_java_archive
    sdl = android_build.options("SDL")

    assert_includes sdl, "-DSDL_SHARED=ON"
    assert_includes sdl, "-DSDL_STATIC=OFF"
    assert_includes sdl, "-DSDL_ANDROID_JAR=OFF"
  end

  # SDLActivity checks that libSDL3.so is its own release
  # (SDLActivity.java, nativeGetVersion), so the host's Java classes are
  # the release this build compiles.
  def test_the_android_hosts_sdl_java_is_the_release_built_here
    activity = File.read(File.join(ROOT, "ext/lota/phone/host/android/src/main/java/org/libsdl/app/SDLActivity.java"))
    version = %w[MAJOR MINOR MICRO].map { |part| activity[/SDL_#{part}_VERSION = (\d+);/, 1] }.join(".")
    sdl = AndroidBuild::ARCHIVES.find { |archive| archive.name == "SDL" }

    assert_equal "SDL3-#{version}", sdl.directory
  end

  def test_freetype_links_the_static_zlib_built_before_it
    freetype = android_build.options("FreeType", "/r/arm64-v8a")

    assert_includes freetype, "-DZLIB_LIBRARY=/r/arm64-v8a/lib/libz.a"
    assert_includes freetype, "-DFT_DISABLE_BZIP2=ON"
  end

  def test_build_refuses_without_an_ndk
    error = assert_raises(AndroidBuild::Failure) { AndroidBuild.new(root: "/r", ndk: nil).build }

    assert_includes error.message, "ANDROID_NDK_ROOT"
  end

  def test_build_refuses_before_fetch
    in_tree do |root|
      ndk = File.join(root, "ndk")
      FileUtils.mkdir_p(File.join(ndk, "build/cmake"))
      File.write(File.join(ndk, "build/cmake/android.toolchain.cmake"), "")
      error = assert_raises(AndroidBuild::Failure) do
        AndroidBuild.new(root: "tmp/android/deps", ndk:, repository: root, out: StringIO.new).build
      end

      assert_includes error.message, "vendor/sources/android/zlib-1.3.tar.gz is missing"
    end
  end

  def test_libtheora_finds_ogg_in_the_abis_tree_and_libmodplug_is_built_as_old_cpp
    assert_equal %w[--with-ogg=/r/x86_64 --disable-examples --disable-encode],
      android_build.options("libtheora", "/r/x86_64")
    assert_equal ["CXXFLAGS=-O2 -fPIC -std=gnu++14"], android_build.options("libmodplug")
    assert_equal %w[-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--undefined-version], android_build.options("zlib")
  end

  def test_a_library_with_no_options_is_refused
    assert_raises(ArgumentError) { android_build.options("physfs") }
  end

  # What stands in for SourceArchive: records each archive it is made for,
  # and fails with +failure+.
  class Sources
    attr_reader :fetched, :verified, :roots

    def initialize(failure = nil)
      @failure = failure
      @fetched = []
      @verified = []
      @roots = []
    end

    def new(archive, root:, out: nil)
      @roots << [root, out]
      Struct.new(:sources, :archive) do
        def fetch = sources.take(sources.fetched, archive)
        def verify! = sources.take(sources.verified, archive)
      end.new(self, archive)
    end

    def take(list, archive)
      raise SourceArchive::Failure, @failure if @failure

      list << archive.name
    end
  end

  # What a build's commands are run by, in place of Open3.popen2e: records
  # each one, installs zlib's libraries, and fails a command that holds
  # +failing+. As a process would, it needs the folder it runs in.
  class Commands
    Status = Struct.new(:success?)

    attr_reader :ran, :shared_zlib

    def initialize(failing: nil)
      @failing = failing
      @ran = []
      @shared_zlib = []
    end

    def call(environment, *command, chdir:)
      raise Errno::ENOENT, chdir unless File.directory?(chdir)

      @shared_zlib.concat(Dir.glob("#{chdir}/*/lib/libz.so*")) if command.last.include?("libogg")
      @ran << [environment, command, chdir]
      install_zlib(command.last) if command[0, 2] == %w[cmake --install] && command.last.include?("zlib")
      failed = @failing && command.include?(@failing)
      output = StringIO.new((1..50).map { |line| "output line #{line}\n" }.join)
      yield StringIO.new, output, Struct.new(:value).new(Status.new(!failed))
    end

    private def install_zlib(build)
      prefix = File.join(File.dirname(build, 3), File.basename(File.dirname(build)), "lib")
      FileUtils.mkdir_p(prefix)
      %w[libz.a libz.so libz.so.1].each { |name| File.write(File.join(prefix, name), "") }
    end
  end

  # An NDK as far as the build reads one, under +root+.
  def ndk_tree(root, revision: "30.0.16248370", llvm: true)
    ndk = File.join(root, "ndk")
    write(ndk, "build/cmake/android.toolchain.cmake")
    write(ndk, "source.properties", "Pkg.Desc = Android NDK\nPkg.Revision = #{revision}\n") if revision
    FileUtils.mkdir_p(File.join(ndk, "toolchains/llvm/prebuilt/linux-x86_64/bin")) if llvm
    ndk
  end

  # Runs the block with the archives taken as fetched, the build's commands
  # run by +commands+, and four jobs.
  def building(commands = Commands.new, sources = Sources.new)
    replacing(SourceArchive, :new, sources.method(:new)) do
      replacing(Open3, :popen2e, -> (*command, **options, &block) { commands.call(*command, **options, &block) }) do
        replacing(Jobs, :count, -> { 4 }) { yield commands, sources }
      end
    end
  end

  def deps(root, ndk, out: StringIO.new) = AndroidBuild.new(root: "deps", ndk:, repository: root, out:)

  def test_fetch_takes_every_archive_into_the_repository_and_says_where_each_is_from
    out = StringIO.new
    building do |_, sources|
      AndroidBuild.new(root: "deps", ndk: nil, repository: "/repo", out:).fetch

      assert_equal AndroidBuild::ARCHIVES.map(&:name), sources.fetched
      assert_equal [[File.expand_path("/repo"), out]], sources.roots.uniq
    end
    zlib = AndroidBuild::ARCHIVES.first
    assert_equal "✅ #{zlib.path} is #{zlib.url}, SHA-256 #{zlib.sha256}\n", out.string.lines.first
  end

  def test_without_somewhere_of_its_own_to_report_fetch_prints_to_standard_output
    building do |_, sources|
      out = nil
      output, = capture_io do
        out = $stdout
        AndroidBuild.new(root: "deps", ndk: nil, repository: "/repo").fetch
      end

      assert_equal AndroidBuild::ARCHIVES.size, output.lines.size
      assert_same out, sources.roots.first.last
    end
  end

  def test_an_archive_that_cannot_be_fetched_fails_the_build_with_why
    building(Commands.new, Sources.new("zlib did not download")) do
      error = assert_raises(AndroidBuild::Failure) { android_build.fetch }

      assert_equal "zlib did not download", error.message
    end
  end

  def test_each_library_is_unpacked_and_built_for_each_abi_with_the_ndk
    in_tree do |root|
      ndk = ndk_tree(root)
      out = StringIO.new
      building do |commands, sources|
        assert_equal File.join(root, "deps"), deps(root, ndk, out:).build

        assert_equal AndroidBuild::ARCHIVES.map(&:name), sources.verified
        zlib, theora = %w[zlib libtheora].map { |name| AndroidBuild::ARCHIVES.find { |archive| archive.name == name } }
        tree = File.join(root, "deps/x86_64")
        parent = File.join(root, "deps/src/x86_64")
        build = File.join(root, "deps/build/x86_64", zlib.directory)
        ran = commands.ran.map { |_, command, _| command }
        configured = %W[cmake -S #{parent}/#{zlib.directory} -B #{build}] +
          deps(root, ndk).cmake_options("x86_64") + deps(root, ndk).options("zlib", tree)
        assert_includes ran, ["cmake", "-E", "tar", "xf", File.join(root, zlib.path)]
        assert_includes ran, configured
        assert_includes ran, ["cmake", "--build", build]
        assert_includes ran, ["cmake", "--install", build]

        environment, configure, folder = commands.ran.find do |_, command, dir|
          command.first == "sh" && dir == File.join(parent, theora.directory, "build")
        end
        bin = File.join(ndk, "toolchains/llvm/prebuilt/linux-x86_64/bin")
        assert_equal [
          "sh",
          "../configure",
          "--prefix=#{tree}",
          "--host=x86_64-linux-android",
          "--enable-static",
          "--disable-shared",
          "--with-ogg=#{tree}",
          "--disable-examples",
          "--disable-encode",
], configure
        assert_equal(
          {
            "CC" => "#{bin}/x86_64-linux-android34-clang",
            "CXX" => "#{bin}/x86_64-linux-android34-clang++",
            "AR" => "#{bin}/llvm-ar",
            "RANLIB" => "#{bin}/llvm-ranlib",
            "STRIP" => "#{bin}/llvm-strip",
            "CFLAGS" => "-O2 -fPIC",
            "CXXFLAGS" => "-O2 -fPIC",
          }, environment
        )
        assert_includes commands.ran, [environment, %w[make -j4 install], folder]
        assert_equal ["libz.a"], Dir.children(File.join(tree, "lib"))
        assert_empty commands.shared_zlib, "zlib's shared library was there while a later library was built"
      end
      assert_includes out.string, "✅ Built SDL for arm64-v8a\n"
      assert_includes out.string, "✅ Built LÖVE's Android dependencies for arm64-v8a and x86_64: #{root}/deps\n"
      assert_includes File.read(File.join(root, "deps/build.log")), "$ cmake --install "
    end
  end

  def test_what_is_built_is_kept_until_the_ndk_changes
    in_tree do |root|
      ndk = ndk_tree(root)
      building { deps(root, ndk).build }
      write(root, "deps/x86_64/lib/kept", "")
      out = StringIO.new

      building do |commands, _|
        assert_equal File.join(root, "deps"), deps(root, ndk, out:).build
        assert_empty commands.ran
      end
      assert_equal "✅ LÖVE's Android dependencies are current: #{root}/deps\n", out.string

      ndk_tree(root, revision: "31.0.1")
      building do |commands, _|
        deps(root, ndk).build
        refute_empty commands.ran
      end
      refute_path_exists File.join(root, "deps/x86_64/lib/kept")
      assert_includes File.read(File.join(root, "deps/dependencies.stamp")), "ndk 31.0.1"
    end
  end

  def test_an_ndk_that_states_no_revision_is_stamped_without_one
    in_tree do |root|
      ndk = ndk_tree(root, revision: nil)
      building { deps(root, ndk).build }

      assert File.read(File.join(root, "deps/dependencies.stamp")).end_with?("\nndk ")
    end
  end

  def test_a_folder_that_is_no_ndk_is_refused
    in_tree do |root|
      error = assert_raises(AndroidBuild::Failure) { deps(root, root).build }

      assert_includes error.message, "android.toolchain.cmake is missing; ANDROID_NDK_ROOT names no NDK"
    end
  end

  def test_an_ndk_without_compilers_is_refused_when_autotools_needs_them
    in_tree do |root|
      ndk = ndk_tree(root, llvm: false)
      building do
        error = assert_raises(AndroidBuild::Failure) { deps(root, ndk).build }

        assert_equal "#{ndk} has no LLVM toolchain", error.message
      end
    end
  end

  def test_a_step_that_fails_stops_the_build_with_the_end_of_its_log
    in_tree do |root|
      ndk = ndk_tree(root)
      building(Commands.new(failing: "--build")) do |commands, _|
        error = assert_raises(AndroidBuild::Failure) { deps(root, ndk).build }

        assert_includes error.message, "cmake --build #{root}/deps/build/arm64-v8a"
        assert_includes error.message, "failed; the end of #{root}/deps/build.log:\noutput line 11\n"
        assert error.message.end_with?("output line 50\n")
        assert_equal "--build", commands.ran.last[1][1]
      end
      refute_path_exists File.join(root, "deps/dependencies.stamp")
    end
  end
end
