# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig"
require_relative "engine"
require_relative "extension"
require_relative "../../../lib/lota/version"

module Lota
  # What a phone's extconf.rb does before it writes its Makefile: finds or
  # builds what links Lota's extension for one target, from a clone of
  # Lota, from the prebuilt engine, or from the prebuilt engine and
  # extension. PhoneBuild::Ios and PhoneBuild::Android are the two phones.
  # phone/ios.rb and phone/android.rb hand it mkmf's functions.
  class PhoneBuild
    # Raised when the build can't go on.
    class Failure < StandardError; end

    # What the Makefile links the extension with: the archives, the
    # linker's flags, and the C file that has Init_native.
    Link = ::Data.define(:archives, :flags, :source)

    # [target] One of PhoneEngine::TARGETS.
    # [ext] Lota's ext/lota.
    # [config] mkmf's with_config, which answers an option of
    #          `bundle config build.lota`, or its second argument.
    # [find] mkmf's find_executable.
    # [dir] The folder the Makefile is written in, where the build works.
    # [ruby] The phone Ruby's RbConfig::CONFIG.
    # [env] The environment, which CMake inherits when it is ENV.
    # [run] Runs a command as Kernel#system does.
    # [out] Where progress goes.
    # [fetching] PhoneEngine.new's +pin+ and +transport+.
    def initialize(target, ext:, config:, find:, dir: Dir.pwd, ruby: RbConfig::CONFIG, env: ENV,
      run: Kernel.method(:system), out: $stdout, **fetching
    )
      @target = target
      @ext = ext
      @config = config
      @find = find
      @dir = dir
      @ruby = ruby
      @env = env
      @run = run
      @out = out
      @fetching = fetching
    end

    # The Link for the target. Raises Failure, or PhoneEngine::Failure,
    # when there is none to be had.
    def link
      headers = PhoneExtension::Headers.of(@ruby)
      keep = option("lota-extension-out")
      fledge = keep && fledge_tag
      clone = option("lota-source")
      engine, extension = fetch(headers, keep) unless clone
      archives, lines = extension ? prebuilt(engine, extension) : compile(clone, engine)
      keep_extension(keep, archives.first, lines, engine:, headers:, fledge:) if keep
      libraries, flags = lines.partition { |line| line.end_with?(".a") }
      Link.new(archives: arrange(archives + libraries), flags:, source: self.class::SOURCE)
    end

    private def option(name, default = nil)
      @config.call(name, default)
    end

    private def needed(name, what)
      option(name) or raise Failure, "Lota's #{self.class::NAME} build #{what}"
    end

    private def fledge_tag
      option("lota-extension-fledge") or raise Failure, "--with-lota-extension-out needs " \
        "--with-lota-extension-fledge=TAG, the tag of the Fledge running the build"
    end

    # The clone at +path+, which must have LÖVE's sources.
    private def checked(path)
      clone = File.expand_path(path, @dir)
      return clone if File.exist?(File.join(clone, "vendor/love/src/common/Object.h"))

      raise Failure, "#{clone} has no vendor/love; run git submodule update --init there"
    end

    # The folders the prebuilt engine and extension are unpacked in; the
    # second is +nil+ when the extension is to be compiled.
    private def fetch(headers, keep)
      cache = option("lota-engine-cache", PhoneEngine.cache(@env))
      url = option("lota-engine-url")
      engine = PhoneEngine.new(@target, ext: @ext, url:, out: @out, **@fetching).fetch(cache:)
      extension = PhoneExtension.new(@target, ext: @ext, url:, out: @out, headers:,
        compiles: !option("rice-dir").nil?, **@fetching)
      [engine, (extension.fetch(cache:) if extension.pinned? && !keep)]
    end

    private def archive_of(folder)
      File.join(folder, "liblota_engine.a")
    end

    # The archives and linker's lines of the prebuilt engine and extension.
    private def prebuilt(engine, extension)
      [[File.join(extension, "lib/liblota_native.a"), archive_of("#{engine}/lib")], PhoneExtension.link(extension, engine)]
    end

    # Compiles the extension with CMake, over the prebuilt +engine+ or,
    # without one, over the engine of +clone+, and returns the archives and
    # phone_link.txt's lines.
    private def compile(clone, engine)
      engine_options = clone ? source_options(checked(clone)) : ["-DLOTA_ENGINE_DIR:PATH=#{engine}"]
      rice = needed("rice-dir", "needs --with-rice-dir=DIR, the rice gem's directory")
      @env["CMAKE_TOOLCHAIN_FILE"] or raise Failure, "Lota's #{self.class::NAME} build needs CMAKE_TOOLCHAIN_FILE, " \
        "which #{self.class::FLEDGE_COMMAND} sets"

      cmake = @find.call("cmake") or raise Failure, "Lota's extension builds with CMake, which is not on PATH."
      # A new folder for each target, which is how CMake reads the toolchain
      # from the environment (cmake-env-variables(7), CMAKE_TOOLCHAIN_FILE).
      build = File.join(@dir, "lota-build")
      prepare
      @run.call(*configure(cmake, build, engine_options, rice)) or
        raise Failure, "CMake could not configure Lota for #{@target} (its output is above)."
      @run.call(cmake, "--build", build, "--target", "lota_native") or
        raise Failure, "CMake could not build Lota for #{@target}."

      archives = [File.join(build, "lib/lota/liblota_native.a"), archive_of(engine ? "#{engine}/lib" : "#{build}/engine")]
      [archives, File.readlines(File.join(build, "phone_link.txt"), chomp: true).reject(&:empty?)]
    end

    private def configure(cmake, build, engine_options, rice)
      command = [cmake, "-S", @ext, "-B", build]
      command += %w[-G Ninja] if @find.call("ninja")
      command + [
        "-DCMAKE_BUILD_TYPE=Release",
        *engine_options,
        "-DRICE_DIR:PATH=#{File.expand_path(rice, @dir)}",
        "-DLOTA_RUBY_INCLUDE_DIRS=#{[@ruby['rubyhdrdir'], @ruby['rubyarchhdrdir']].uniq.join(';')}",
        "-DLOTA_NATIVE_TEST=OFF",
        "-DLOTA_SANITIZE=OFF",
      ]
    end

    # Packs the compiled extension into +into+ as the bundle a release
    # publishes.
    private def keep_extension(into, archive, lines, engine:, headers:, fledge:)
      unless engine
        raise Failure, "--with-lota-extension-out keeps an extension built against a prebuilt engine, not one from " \
          "source"
      end

      path = PhoneExtension.pack(into: File.expand_path(into, @dir), target: @target, archive:, link: lines,
        engine:, ext: @ext, headers:, fledge:, version: VERSION)
      @out.puts("Lota's extension for #{@target}, kept: #{path}")
    end

    # What a phone does to the environment before CMake runs.
    private def prepare
    end

    # iPhone's and iPad's slices.
    class Ios < PhoneBuild
      NAME = "iOS"
      FLEDGE_COMMAND = "fledge ios project"
      # Android's entry point sits beside this one (phone/native_android.c).
      SOURCE = "native_ios.c"

      # +link+ makes a link to a file, as FileUtils.ln_sf does.
      def initialize(target, link: FileUtils.method(:ln_sf), **)
        super(target, **)
        @symlink = link
      end

      private def source_options(clone)
        sdl3 = needed("lota-sdl3", "from source needs --with-lota-sdl3=DIR, from rake ios:sdl3")
        [
          "-DENGINE_SOURCE_DIR:PATH=#{File.join(clone, 'vendor/love')}",
          "-DENGINE_DEPS_DIR:PATH=#{File.join(clone, 'vendor/love-apple-dependencies')}",
          "-DLOTA_IOS_SDL3_DIR:PATH=#{File.join(File.expand_path(sdl3, @dir), @target)}",
        ]
      end

      # Apple's archivers write each member's date unless told not to, so a
      # kept archive (--with-lota-extension-out) holds none.
      private def prepare
        @env["ZERO_AR_DATE"] = "1"
      end

      # Of each static library the extension links from outside the folder
      # this gem builds in, Fledge makes a framework that the app links too,
      # since the app's host may call it, and links that framework with no
      # other archive. The host calls SDL3 (Host/main.m), which has to be
      # one copy. LÖVE's engine and its libraries need one another and only
      # the extension calls them, so it links them from this folder, by a
      # link to each.
      private def arrange(archives)
        shared, own = archives.partition { |archive| File.basename(archive) == "libSDL3.a" }
        own.map.with_index do |archive, index|
          File.join(@dir, "lota-libraries", index.to_s, File.basename(archive)).tap do |path|
            FileUtils.mkdir_p(File.dirname(path))
            @symlink.call(archive, path)
          end
        end + shared
      end
    end

    # Android's ABIs.
    class Android < PhoneBuild
      NAME = "Android"
      FLEDGE_COMMAND = "fledge android project"
      # iOS's entry point sits beside this one (phone/native_ios.c).
      SOURCE = "native_android.c"

      private def source_options(clone)
        deps = needed("lota-android-deps", "from source needs --with-lota-android-deps=DIR, from rake android:deps")
        sdl3 = option("lota-sdl3", deps)
        abi = @target.delete_prefix("android-")
        [
          "-DENGINE_SOURCE_DIR:PATH=#{File.join(clone, 'vendor/love')}",
          "-DLOTA_ANDROID_SDL3_DIR:PATH=#{File.join(File.expand_path(sdl3, @dir), abi)}",
          "-DLOTA_ANDROID_DEPS_DIR:PATH=#{File.join(File.expand_path(deps, @dir), abi)}",
        ]
      end

      private def arrange(archives)
        archives
      end
    end
  end
end
