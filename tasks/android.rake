# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "android_build"
require_relative "android_player_app"
require_relative "phone_gem"
require_relative "phone_notices"
require_relative "engine_sources"

# LÖVE's dependencies for an Android app's ABIs (tasks/android_build.rb),
# which a Fledge project points Lota's extension at with
# bundle config build.lota --with-lota-android-deps=tmp/android/deps, and
# the engine's Android source list, which only a computer with the NDK
# can evaluate, so neither is part of the gate.
ANDROID_BUILD = AndroidBuild.new(root: "tmp/android/deps")

namespace :android do
  desc "Build LÖVE's dependencies for Android's arm64-v8a and x86_64 into tmp/android/deps, with ANDROID_NDK_ROOT"
  task :deps do
    ANDROID_BUILD.fetch
    ANDROID_BUILD.build
  rescue AndroidBuild::Failure, SourceArchive::Failure => e
    abort "❌ #{e.message}"
  end

  desc "Install the NDK Lota builds with into tmp/android/ndk, on x86-64 Linux without an Android SDK, and print " \
    "its ANDROID_NDK_ROOT"
  task :ndk do
    abort "❌ rake android:ndk installs Linux's NDK; elsewhere use sdkmanager \"ndk;30.0.16248370\"" unless
      RUBY_PLATFORM.start_with?("x86_64-linux")

    root = File.expand_path(File.join("tmp/android/ndk", AndroidBuild::NDK.directory))
    unless File.file?(File.join(root, "source.properties"))
      SourceArchive.new(AndroidBuild::NDK, root: ".").fetch
      FileUtils.rm_rf(File.dirname(root))
      FileUtils.mkdir_p(File.dirname(root))
      sh "unzip", "-q", AndroidBuild::NDK.path, "-d", File.dirname(root)
    end
    puts "ANDROID_NDK_ROOT=#{root}"
  rescue SourceArchive::Failure => e
    abort "❌ #{e.message}"
  end

  desc "Write the NOTICES.txt of a Fledge project's Android app into PROJECT, with OpenAL Soft's source in its sources folder"
  task :notices, [:project] do |_, args|
    project = args[:project] or abort "❌ Name the phone project: rake android:notices[PROJECT]"
    abort "❌ #{project} is not a folder" unless File.directory?(project)

    notices = PhoneNotices.new(licensing: Licensing.load("ext/lota/licenses.rb"), phone: "Android", root: ".")
    notices.fetch
    notices.write(project)
    puts "✅ Wrote #{File.join(project, Lota::Notices::FILE)}"
  rescue Licensing::Invalid, Licensing::Unrecorded, SourceArchive::Failure => e
    abort "❌ #{e.message}"
  end

  desc "Build Lota's app for Android, which plays a .lota opened with it, into OUT (dist/android-player), after " \
    "rake android:deps, with ANDROID_NDK_ROOT, an Android SDK, and Java 17 or newer"
  task :player, [:out] do |_, args|
    gem = PhoneGem.new(root: Dir.pwd, out: "tmp/phone")
    gem.build
    app = AndroidPlayerApp.new(root: Dir.pwd, gem_folder: gem.folder, out: args[:out] || "dist/android-player",
      version: gem.version || Lota::VERSION, rice: Gem::Specification.find_by_name("rice").gem_dir)
    app.write
    Rake::Task["android:notices"].invoke(app.project)
    apks = app.build { |folder, command| Bundler.with_unbundled_env { system(*command, chdir: folder) } }
    puts "✅ Built #{apks.join(' and ')}"
  rescue AndroidPlayerApp::Failure, PhoneGem::Failure, Release::Refusal => e
    abort "❌ #{e.message}"
  end

  # The engine's Android source list, evaluated with the NDK's toolchain.
  android_sources = lambda do
    ndk = ENV["ANDROID_NDK_ROOT"] || ENV["ANDROID_NDK_HOME"] or abort "❌ Set ANDROID_NDK_ROOT to the NDK"
    EngineSources.new(
      source: "vendor/love", build: "tmp/engine/sources/android",
      cmake_args: EngineSources.cmake_args("android", ndk:),
      label: EngineSources.label(`git -C vendor/love rev-parse HEAD`.strip, "android")
    )
  end

  desc "Regenerate ext/lota/engine/sources_android.cmake from vendor/love, with ANDROID_NDK_ROOT"
  task :sources do
    android_sources.call.write("ext/lota/engine/sources_android.cmake")
    puts "✅ Wrote ext/lota/engine/sources_android.cmake"
  end

  namespace :sources do
    desc "Fail if ext/lota/engine/sources_android.cmake differs from what vendor/love generates"
    task :check do
      problems = android_sources.call.problems("ext/lota/engine/sources_android.cmake")
      abort <<~ERROR if problems.any?
        ❌ ext/lota/engine/sources_android.cmake does not match vendor/love:
        #{problems.map { |line| "  #{line}" }.join("\n")}

        Review the change, then run `bundle exec rake android:sources` to regenerate it.
      ERROR

      puts "✅ ext/lota/engine/sources_android.cmake matches vendor/love"
    end
  end
end
