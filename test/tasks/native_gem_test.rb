# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/native_gem"
require "digest"
require "json"
require "lota/notices"
require "stringio"
require "rubygems/package"

module Lota
  # NativeGem builds the precompiled gem from rake compile's bundle and the
  # frameworks it loads. Building takes a few seconds, so the gem is built
  # once and every test reads it.
  class ::NativeGemTest < Minitest::Test
    include TreeHelper

    BUNDLE = "lib/lota/native.#{RbConfig::CONFIG['DLEXT']}".freeze

    # The platform the gem is built on, which it is built for.
    LINUX = RUBY_PLATFORM.include?("linux")
    FORMAT = NativeFormat.host

    SDL3 = "lib/lota/frameworks/SDL3.framework/Versions/A"
    FRAMEWORKS = %w[
      SDL3.framework
      freetype.framework
      harfbuzz.framework
      OpenAL-Soft.framework
      libmodplug.framework
      theora.framework
      vorbis.framework
      ogg.framework
  ].freeze

    # On Linux, the libraries the bundle needs, then what they need: SDL3
    # for the window and events, FreeType and HarfBuzz for text, OpenAL Soft
    # to play sound, libmodplug and libvorbisfile to decode it, libtheoradec
    # and libogg to decode video, and zlib, then libvorbis, which
    # libvorbisfile needs.
    LIBRARIES = %w[
      libSDL3.so.0
      libfreetype.so.6
      libharfbuzz.so
      libopenal.so.1
      libmodplug.so.1
      libtheoradec.so.2
      libvorbisfile.so.3
      libogg.so.0
      libz.so.1
      libvorbis.so.0
  ].freeze

    # What the gem carries the bundle's dependencies as, and OpenAL Soft's
    # and FreeType's names among them.
    CARRIED = LINUX ? LIBRARIES : FRAMEWORKS
    OPENAL = LINUX ? "libopenal.so.1" : "OpenAL-Soft.framework"
    FREETYPE = LINUX ? "libfreetype.so.6" : "freetype.framework"
    DIRECTORY = "lib/lota/#{FORMAT.directory}".freeze

    # The repository's own record, read afresh, so a test may take an entry
    # out of it.
    def self.licensing
      Licensing.load(File.join(ROOT, "ext/lota/licenses.rb"))
    end

    # A NativeGem of rake compile's bundle, as rake package:native builds it.
    def self.native_gem(gemspec: "lota.gemspec", licensing: self.licensing)
      NativeGem.new(root: ROOT, gemspec:, bundle: BUNDLE, build: "tmp/engine/build", licensing:,
        licenses: %w[LICENSES ext/lota/licenses],
        dependencies: LINUX ? "tmp/dependencies/installdir" : "vendor/love-apple-dependencies")
    end

    # The built gem's specification and the directory it unpacked to.
    def self.built
      @built ||= begin
        work = File.realpath(Dir.mktmpdir("lota-native-gem-test"))
        Minitest.after_run { FileUtils.rm_rf(work) }
        package = Gem::Package.new(native_gem.build(work))
        unpacked = File.join(work, "unpacked")
        package.extract_files(unpacked)
        [package.spec, unpacked]
      end
    end

    def spec = self.class.built.first
    def unpacked = self.class.built.last

    def codesign_verify(path)
      Open3.capture2e("codesign", "--verify", "--strict", "--verbose=2", path)
    end

    # Apple Silicon on macOS; on Linux, this machine's processor with glibc,
    # which RubyGems does not match on musl.
    def test_it_is_a_platform_gem_for_this_machine_and_this_rubys_minor_version
      platform = LINUX ? "#{RbConfig::CONFIG['host_cpu']}-linux-gnu" : "arm64-darwin"

      assert_equal Gem::Platform.new(platform), spec.platform
      assert_equal "lota-#{spec.version}-#{platform}.gem", spec.file_name
      assert_equal Gem::Requirement.new(">= 4.1.0", "< 4.2.dev"), spec.required_ruby_version
      assert spec.platform =~ Gem::Platform.local
      refute spec.platform =~ Gem::Platform.new("#{RbConfig::CONFIG['host_cpu']}-linux-musl") if LINUX
    end

    # gem install compiles nothing, and so needs neither Rice nor CMake.
    def test_it_has_no_extension_to_compile_and_no_runtime_dependency
      assert_empty spec.extensions
      assert_empty spec.runtime_dependencies
    end

    def test_it_ships_the_source_gems_files_with_the_bundle_frameworks_and_licensing
      source = Gem::Specification.load(File.join(ROOT, "lota.gemspec")).files

      assert_empty source.grep_v(%r{\ALICENSES/}).grep_v(NativeGem::UNREAD) - spec.files
      assert_includes spec.files, BUNDLE
      assert_includes spec.files, "REUSE.toml"
      if LINUX
        assert_equal LIBRARIES.map { |name| "#{DIRECTORY}/#{name}" }.sort, spec.files.grep(%r{\A#{DIRECTORY}/}).sort
      else
        FRAMEWORKS.each { |name| assert_includes spec.files, "lib/lota/frameworks/#{name}/Versions/A/Resources/Info.plist" }
        assert_includes spec.files, "#{SDL3}/SDL3"
        assert_includes spec.files, "#{SDL3}/_CodeSignature/CodeResources"
      end
      assert_empty spec.files.grep(%r{\ANOTICES/})
    end

    # The extension's source stays with the extension, whatever a phone build
    # alone reads or RBS skips. An app on Windows has the gem's files at the
    # deepest of its paths. Frameworks are macOS's.
    def test_it_leaves_out_what_no_desktop_app_is_built_from
      assert_empty spec.files.grep(%r{\A(?:sig/_internal|ext/lota/phone/host)/})
      kept = %w[
        CMakeLists.txt
        engine/mesh.patch
        engine/sources_linux.cmake
        native/generated/graphics_particle_system.cpp
        phone/target.rb
        preload/preload_windows.cpp
      ]
      left_out = %w[
        engine/sources_ios.cmake
        engine/dependencies_android.cmake
        engine/coreaudio.patch
        native/audio_session_ios.mm
        phone/ios.rb
        phone/engines.txt
      ]
      assert_empty kept.map { |file| "ext/lota/#{file}" } - spec.files
      assert_empty spec.files & left_out.map { |file| "ext/lota/#{file}" }
      longest = "ext/lota/native/generated/graphics_particle_system.cpp".size
      assert_empty(spec.files.grep_v(%r{\Alib/lota/frameworks/}).select { |file| file.size > longest })
    end

    # The REUSE tool, run on the unpacked gem, finds every file's copyright
    # and license, and a text for each license and no other.
    def test_the_gem_is_reuse_compliant
      output, status = Open3.capture2e("reuse", "--root", unpacked, "lint")

      assert status.success?, output
    end

    # LICENSES holds what the gem's files use: the licenses of the
    # frameworks and bundled libraries, from ext/lota/licenses, and the
    # repository's CC0-1.0, which lib/lota/fuse/fledge.lock is under. SDL's
    # dlmalloc and PDCLib code are under it too, but neither platform's SDL
    # compiles them, since both define HAVE_MALLOC and HAVE_STRTOK_R. Each
    # platform's libraries bring their own: libm's SunPro and bzip2's on
    # Linux, and on macOS the Unicode license HarfBuzz 6.0.0's data was under.
    def test_the_gem_ships_the_license_texts_its_files_use_and_no_other
      licenses = spec.files.grep(%r{\ALICENSES/}).map { |path| File.basename(path, ".txt") }

      assert_includes licenses, "FTL"
      assert_includes licenses, "MIT-Modern-Variant"
      assert_includes licenses, "Bison-exception-2.2"
      assert_includes licenses, "LicenseRef-NVIDIA-Software-2002"
      assert_includes licenses, "LicenseRef-LZMA-SDK-Public-Domain"
      assert_includes licenses, "LicenseRef-Noise1234-Public-Domain"
      assert_includes licenses, "Unlicense"
      assert_includes licenses, "AGPL-3.0-or-later"
      assert_includes licenses, "MIT-0"
      assert_includes licenses, "LicenseRef-libmodplug-Public-Domain"
      %w[TU-Berlin-1.0 MIT-open-group ISC LicenseRef-libmodplug-MikMod].each { |id| assert_includes licenses, id }
      assert_includes licenses, "CC0-1.0"
      if LINUX
        %w[SunPro HPND-sell-variant bzip2-1.0.6 Unicode-3.0].each { |id| assert_includes licenses, id }
      else
        assert_includes licenses, "Unicode-DFS-2016"
        %w[SunPro bzip2-1.0.6].each { |id| refute_includes licenses, id }
      end
      assert_equal File.read(File.join(ROOT, "ext/lota/licenses/LICENSE-FTL.txt")),
        File.read(File.join(unpacked, "LICENSES/FTL.txt"))
      assert_equal File.read(File.join(ROOT, "LICENSES/Zlib.txt")), File.read(File.join(unpacked, "LICENSES/Zlib.txt"))
    end

    # The gem's REUSE.toml is the repository's, then the record's
    # annotations: the bundle's, with the works the linker put in it, each
    # framework's, and OpenAL Soft's source archive's. Every work the bundle
    # carries has its license recorded, so none is pending.
    def test_the_reuse_toml_annotates_the_bundle_and_each_framework
      toml = File.read(File.join(unpacked, "REUSE.toml"))

      assert toml.start_with?(File.read(File.join(ROOT, "REUSE.toml")))
      assert_includes toml, %(path = "#{BUNDLE}")
      CARRIED.each { |name| assert_includes toml, %(path = "#{FORMAT.annotation("#{DIRECTORY}/#{name}")}") }
      assert_includes toml, %("2005-2021 Lode Vandevenne")
      assert_includes toml, %("2006-present LOVE Development Team")
      assert_includes toml, %("OFL-1.1")
      assert_includes toml, %("GPL-3.0-or-later WITH Bison-exception-2.2")
      assert_includes toml, %("Unlicense OR MIT-0")
      assert_includes toml, %(path = "sources/openal-soft-1.24.3.tar.bz2")
      assert_includes toml, %([[annotations]]\npath = "notices.json"\nprecedence = "override"\n)
      assert_includes toml, %("2012-2013 Boolsheet")
      assert_empty toml.lines.grep(/\A#   /)
    end

    # The gem carries the manifest that Lota::Fuse writes an app's notices from
    # (Lota::Notices): the works the linker put in the bundle, but Lota's
    # own, and each framework or library, OpenAL Soft's with its source
    # archive, and Lota::Notices reads it and the gem's LICENSES whole.
    def test_the_gem_carries_the_manifest_of_its_notices
      manifest = JSON.parse(File.read(File.join(unpacked, "notices.json")))
      components = manifest.fetch("components").to_h { |component| [component.fetch("name"), component] }
      names = CARRIED.map { |name| self.class.licensing.framework_for(name).notice_name }

      assert_includes spec.files, "notices.json"
      assert_empty names - components.keys
      %w[LÖVE Rice LodePNG Box2D PhysicsFS].each do |name|
        assert_equal BUNDLE, components.fetch(name).fetch("file"), name
        refute components.fetch(name).fetch("separate"), name
      end
      refute_includes components.keys, "Lota"
      openal = components.fetch("OpenAL Soft")
      assert_equal "#{DIRECTORY}/#{OPENAL}", openal.fetch("file")
      assert openal.fetch("separate")
      assert_equal "sources/openal-soft-1.24.3.tar.bz2", openal.fetch("source").fetch("file")
      assert File.file?(File.join(unpacked, openal.fetch("source").fetch("file")))
      assert_includes components.fetch("FreeType").fetch("credit"), "The FreeType Project (www.freetype.org)"
      components.each_value { |component| assert File.exist?(File.join(unpacked, component.fetch("file"))), component.fetch("file") }

      notices = Notices.read(unpacked, platform: FORMAT.platform, gem_folder: "gems/lota")
      assert_includes notices.text, "\nOpenAL Soft 1.24.3\n"
    end

    # OpenAL Soft's license, the GNU Library General Public License, asks
    # for the library's source with its object code (section 4), so the gem
    # carries the release's archive, the one the record names by its
    # SHA-256, and the licenses of everything in it.
    def test_the_gem_carries_openal_softs_source_with_its_framework
      archive = File.join(unpacked, "sources/openal-soft-1.24.3.tar.bz2")
      licenses = spec.files.grep(%r{\ALICENSES/}).map { |path| File.basename(path, ".txt") }

      assert_includes spec.files,
        LINUX ? "#{DIRECTORY}/libopenal.so.1" : "lib/lota/frameworks/OpenAL-Soft.framework/Versions/A/OpenAL-Soft"
      assert_equal "cb5e6197a1c0da0edcf2a81024953cc8fa8545c3b9474e48c852af709d587892",
        Digest::SHA256.file(archive).hexdigest
      %w[LGPL-2.0-or-later GPL-2.0-or-later Python-2.0 LicenseRef-PFFFT].each { |id| assert_includes licenses, id }
    end

    # The package check finds OpenAL Soft's framework, its annotation, and
    # its source archive in the gem, and fails a gem whose archive is gone
    # or is another.
    def test_the_package_check_verifies_the_source_archive_the_gem_carries
      target = PackageCheck::Target.new(name: "lota", dir: ".", packaged: [], native_packaged: [],
        extension: "lib/lota/native", native: self.class.native_gem, refusal: "", smoke: "", games: [])
      out = StringIO.new
      check = PackageCheck.new(root: ROOT, gems: [target], out:)
      check.__send__(:verify_sources, target, unpacked)
      assert_includes out.string, "carries its source sources/openal-soft-1.24.3.tar.bz2"

      in_tree do |work|
        copy = File.join(work, "gem")
        FileUtils.cp_r(unpacked, copy)
        File.write(File.join(copy, "sources/openal-soft-1.24.3.tar.bz2"), "another")
        error = assert_raises(PackageCheck::Failure) { check.__send__(:verify_sources, target, copy) }
        assert_includes error.message, "whose SHA-256 is not the cb5e6197"

        File.delete(File.join(copy, "sources/openal-soft-1.24.3.tar.bz2"))
        error = assert_raises(PackageCheck::Failure) { check.__send__(:verify_sources, target, copy) }
        assert_includes error.message, "lacks sources/openal-soft-1.24.3.tar.bz2"
      end
    end

    # The build checks the archive it copies, so one that is not the
    # release recorded, or none at all, stops it.
    def test_a_source_archive_that_is_missing_or_not_the_one_recorded_stops_the_build
      licensing = self.class.licensing
      recorded = licensing.frameworks.fetch(OPENAL)
      in_tree do |work|
        wrong = File.join(work, "openal.tar.bz2")
        File.write(wrong, "not the release")
        relative = Pathname.new(wrong).relative_path_from(ROOT).to_s
        licensing.frameworks[OPENAL] = recorded.with(source: recorded.source.with(path: relative))
        error = assert_raises(PackageCheck::Failure) { self.class.native_gem(licensing:).build(work) }
        assert_includes error.message, "#{relative} has SHA-256 #{Digest::SHA256.file(wrong).hexdigest}"

        File.delete(wrong)
        error = assert_raises(PackageCheck::Failure) { self.class.native_gem(licensing:).build(work) }
        assert_includes error.message, "#{relative} is missing; run bundle exec rake sources:fetch"
      end
    end

    if LINUX
      # RubyGems warns on every symlink it packages, so each library ships as
      # a file named for the soname it is needed by, with its own rpath at
      # its directory, where the others are, and, as LÖVE's AppImage ships
      # them, without its debugging information.
      def test_each_library_ships_as_a_file_pointing_at_the_others_without_debugging_information
        LIBRARIES.each do |name|
          library = File.join(unpacked, DIRECTORY, name)

          refute File.symlink?(library), name
          assert_equal ["$ORIGIN"], FORMAT.runpath(library), name
          refute_includes run!(unpacked, "readelf", "--section-headers", library), ".debug_info", name
        end
      end

      def test_the_bundle_loads_its_libraries_from_inside_the_gem
        bundle = File.join(unpacked, BUNDLE)

        assert_equal ["$ORIGIN/libraries"], FORMAT.runpath(bundle)
        assert_equal LIBRARIES.map { |name| "libraries/#{name}" }, FORMAT.dependencies(bundle)
        assert_empty FORMAT.escapes(bundle, unpacked)
      end

      # Each library the bundle and the libraries it carries need is one of
      # those libraries or one of the system's the gem may rely on
      # (NativeFormat::ELF::SYSTEM), which libmvec, glibc's vector math, is
      # not: libvorbis on x86_64 needs it unless its build keeps GCC from
      # calling it.
      def test_every_library_the_gem_needs_is_one_it_carries_or_one_the_system_may_provide
        needed = [BUNDLE, *LIBRARIES.map { |name| "#{DIRECTORY}/#{name}" }].flat_map do |path|
          FORMAT.needed(File.join(unpacked, path))
        end

        assert_empty needed.uniq - LIBRARIES - NativeFormat::ELF::SYSTEM
      end

      # A carried library that needs a system library outside that list,
      # as libvorbis built with GCC's vector math needs libmvec, would not
      # load from the gem on every system, and fails the package check.
      def test_a_library_needing_a_system_library_the_gem_may_not_rely_on_escapes_it
        in_tree do |work|
          copy = File.join(work, "gem")
          FileUtils.cp_r(unpacked, copy)
          run!(copy, "patchelf", "--add-needed", "libmvec.so.1", File.join(DIRECTORY, "libvorbis.so.0"))

          assert_equal ["libmvec.so.1 resolves outside #{copy}"], FORMAT.escapes(File.join(copy, BUNDLE), copy)
        end
      end
    else
      # RubyGems warns on every symlink it packages, so the framework ships
      # as the one version directory its install name names, with no headers.
      def test_the_framework_ships_without_symlinks_headers_or_intel_code
        framework = File.join(unpacked, "lib/lota/frameworks/SDL3.framework")

        assert_empty Dir.glob("**/*", File::FNM_DOTMATCH, base: framework).select { |path|
          File.symlink?(File.join(framework, path))
        }
        assert_empty spec.files.grep(%r{\Alib/lota/frameworks/.*(Headers|CMake)})
        assert_equal "arm64\n", run!(unpacked, "lipo", "-archs", "#{SDL3}/SDL3")
      end

      def test_the_bundle_loads_its_frameworks_from_inside_the_gem
        bundle = File.join(unpacked, BUNDLE)
        rpaths = FORMAT.otool("-l", bundle).scan(/^\s+path (\S+) \(offset \d+\)$/).flatten

        assert_equal ["@loader_path/frameworks"], rpaths
        assert_equal FRAMEWORKS.map { |name| "frameworks/#{name}" }, FORMAT.dependencies(bundle)
        assert_empty FORMAT.escapes(bundle, unpacked)
      end

      # dyld looks for what a framework loads through @rpath in that
      # framework's own rpaths first, so vorbis's /Library/Frameworks, as
      # love-apple-dependencies built it, would let an ogg.framework
      # installed there shadow the gem's. Every rpath the gem keeps is
      # relative to its binary.
      def test_no_binary_in_the_gem_keeps_an_rpath_that_is_not_relative_to_it
        binaries = [BUNDLE, *FRAMEWORKS.map { |name| "lib/lota/frameworks/#{name}/Versions/A/#{File.basename(name, '.framework')}" }]
        rpaths = binaries.to_h do |path|
          [path, FORMAT.otool("-l", File.join(unpacked, path)).scan(/^\s+path (\S+) \(offset \d+\)$/).flatten]
        end

        assert_equal({}, rpaths.transform_values { |paths| paths.grep_v(%r{\A@loader_path/}) }.reject { |_, paths| paths.empty? })
        assert_equal ["@loader_path/Frameworks"], rpaths.fetch("#{SDL3}/SDL3")
      end

      # A framework with an rpath outside the gem fails the package check.
      def test_a_framework_with_an_rpath_outside_the_gem_escapes_it
        in_tree do |work|
          copy = File.join(work, "gem")
          FileUtils.cp_r(unpacked, copy)
          run!(copy, "install_name_tool", "-add_rpath", "/Library/Frameworks",
            "lib/lota/frameworks/vorbis.framework/Versions/A/vorbis")

          assert_equal ["rpath /Library/Frameworks of vorbis"], FORMAT.escapes(File.join(copy, BUNDLE), copy)
        end
      end

      def test_every_signature_verifies_strictly_once_unpacked
        [BUNDLE, *FRAMEWORKS.map { |name| "lib/lota/frameworks/#{name}/Versions/A" }].each do |path|
          output, status = codesign_verify(File.join(unpacked, path))

          assert status.success?, output
        end
      end
    end

    # Gem::Package.build builds a gemspec it warns about, so the build has
    # to stop on the warning itself. The gemspec is Lota's without its
    # homepage.
    def test_a_warning_stops_the_build
      in_tree do |work|
        gemspec = write(work, "warned.gemspec", <<~RUBY)
          Gem::Specification.load(#{File.join(ROOT, 'lota.gemspec').inspect}).dup.tap { |spec| spec.homepage = nil }
        RUBY
        relative = Pathname.new(gemspec).relative_path_from(ROOT).to_s
        error = assert_raises(PackageCheck::Failure) { self.class.native_gem(gemspec: relative).build(work) }

        assert_includes error.message, "#{FORMAT.platform}.gem built with warnings:\nWARNING:  no homepage specified"
      end
    end

    def test_a_framework_the_record_lacks_stops_the_build
      licensing = self.class.licensing
      licensing.frameworks.delete(FREETYPE)
      in_tree do |work|
        error = assert_raises(PackageCheck::Failure) { self.class.native_gem(licensing:).build(work) }

        assert_includes error.message, "#{FREETYPE} has no recorded license"
      end
    end

    # LodePNG is compiled into the bundle, so a record without it names its
    # files.
    def test_a_bundled_library_the_record_lacks_stops_the_build
      licensing = self.class.licensing
      licensing.works.reject! { |work| work.name == "LodePNG" }
      in_tree do |work|
        error = assert_raises(PackageCheck::Failure) { self.class.native_gem(licensing:).build(work) }

        assert_includes error.message, "the bundle compiles files no entry in"
        assert_includes error.message, File.join(ROOT, "vendor/love/src/libraries/lodepng/lodepng.h")
      end
    end
  end
end
