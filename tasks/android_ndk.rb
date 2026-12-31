# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "android_build"

# The NDK Lota builds with (AndroidBuild::NDK), unpacked into tmp/android/ndk
# of the folder rake runs in (rake android:ndk), for x86-64 Linux, where no
# Android SDK has it.
class AndroidNdk
  # Raised where the NDK can't be installed.
  class Failure < StandardError; end

  # [platform] RUBY_PLATFORM.
  # [run] Runs a command, as Rake's sh does.
  def initialize(run:, platform: RUBY_PLATFORM)
    @run = run
    @platform = platform
  end

  # Downloads the NDK and unpacks it, unless it is unpacked, and returns its
  # folder, which ANDROID_NDK_ROOT names.
  def install
    unless @platform.start_with?("x86_64-linux")
      raise Failure, "rake android:ndk installs Linux's NDK; elsewhere use sdkmanager \"ndk;30.0.16248370\""
    end

    root = File.expand_path(File.join("tmp/android/ndk", AndroidBuild::NDK.directory))
    unpack(root) unless File.file?(File.join(root, "source.properties"))
    root
  end

  private def unpack(root)
    SourceArchive.new(AndroidBuild::NDK, root: ".").fetch
    FileUtils.rm_rf(File.dirname(root))
    FileUtils.mkdir_p(File.dirname(root))
    @run.call("unzip", "-q", AndroidBuild::NDK.path, "-d", File.dirname(root))
  end
end
