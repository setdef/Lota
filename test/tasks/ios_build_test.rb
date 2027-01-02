# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/ios_build"
require_relative "../../tasks/windows_build"
require "stringio"

# IosBuild builds SDL3 static for each slice of an iOS app. Its options
# are checked here; the build itself runs where Xcode's iOS SDKs are, in
# the iOS jobs that build an app.
class IosBuildTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  # The build's folder, absolute as File.expand_path makes it here: on
  # Windows, a path from the root gains the current drive.
  ROOT_DIR = File.expand_path("/r")

  def ios_build(root = ROOT_DIR) = IosBuild.new(root:, repository: "/repo", out: StringIO.new)

  # The phones' SDL, which Lota takes from SDL's own releases, since
  # LÖVE's dependency repositories give only the desktops theirs.
  def test_sdl_is_the_phones_release
    assert_equal "https://github.com/libsdl-org/SDL/releases/download/release-3.4.22/SDL3-3.4.22.tar.gz",
      IosBuild::SDL.url
    assert_equal "vendor/sources/ios/SDL3-3.4.22.tar.gz", IosBuild::SDL.path
  end

  def test_each_slice_is_arm64_on_its_sdk_for_ios_15_static
    {
      "ios-arm64" => "iphoneos", "ios-arm64-simulator" => "iphonesimulator"
    }.each do |slice, sdk|
      options = ios_build.options(slice)

      assert_includes options, "-DCMAKE_SYSTEM_NAME=iOS"
      assert_includes options, "-DCMAKE_OSX_SYSROOT=#{sdk}"
      assert_includes options, "-DCMAKE_OSX_ARCHITECTURES=arm64"
      assert_includes options, "-DCMAKE_OSX_DEPLOYMENT_TARGET=15.0"
      assert_includes options, "-DCMAKE_INSTALL_PREFIX=#{ROOT_DIR}/#{slice}"
      assert_includes options, "-DSDL_STATIC=ON"
      assert_includes options, "-DSDL_SHARED=OFF"
    end
  end

  def test_an_unknown_slice_is_refused
    assert_raises(KeyError) { ios_build.options("ios-x86_64-simulator") }
  end

  def test_build_refuses_before_fetch
    in_tree do |root|
      error = assert_raises(IosBuild::Failure) { IosBuild.new(root: "tmp/ios", repository: root).build }

      assert_includes error.message, "vendor/sources/ios/SDL3-3.4.22.tar.gz is missing"
    end
  end

  # Runs the block while each command run is noted, and succeeds unless it
  # starts as +failing+ does, and SDL's archive is the one recorded.
  def running(failing: nil, &)
    commands = @commands = []
    run = lambda do |environment, *command, chdir:|
      commands << [environment, *command, chdir]
      ["the output\n", Data.define(:success?).new(command.first(failing.to_a.size) != failing)]
    end
    replacing(Open3, :capture2e, run) do
      archive = Data.define(:calls) do
        def fetch = calls << :fetch
        def verify! = calls << :verify
      end
      replacing(SourceArchive, :new, -> (*, **) { archive.new(commands) }, &)
    end
  end

  def test_build_builds_and_installs_sdl_for_each_slice_with_archives_that_are_alike
    in_tree do |root|
      out = StringIO.new
      build = IosBuild.new(root: "tmp/ios", repository: root, out:)
      running { assert_equal File.join(root, "tmp/ios"), build.build }

      assert_equal :verify, @commands.shift
      assert_equal [{ "ZERO_AR_DATE" => "1" }], @commands.map(&:first).uniq
      assert_equal [File.join(root, "tmp/ios")], @commands.map(&:last).uniq
      assert_equal %w[-E -S --build --install -S --build --install], @commands.map { |command| command[2] }
      assert_equal "#{root}/tmp/ios/build-ios-arm64-simulator", @commands.last[3]
      assert_includes File.read(build.log), "the output\n$ cmake --install"
      assert_includes out.string, "✅ Built SDL SDL3-3.4.22 for ios-arm64 and ios-arm64-simulator"
    end
  end

  def test_build_says_which_step_failed_and_where_its_log_is
    in_tree do |root|
      build = IosBuild.new(root: "tmp/ios", repository: root, out: StringIO.new)
      error = running(failing: %w[cmake --build]) { assert_raises(IosBuild::Failure) { build.build } }

      assert_match(/\Acmake --build \S+ failed in \S+; see #{Regexp.escape(build.log)}\z/, error.message)
      assert_equal "--build", @commands.last[2]
    end
  end

  def test_fetch_downloads_sdls_release_and_says_so
    out, = capture_io { running { IosBuild.new(root: "tmp/ios").fetch } }

    assert_equal [:fetch], @commands
    assert_equal "✅ #{IosBuild::SDL.path} is #{IosBuild::SDL.url}, SHA-256 #{IosBuild::SDL.sha256}\n", out
  end

  def test_fetch_says_why_the_download_failed
    replacing(SourceArchive, :new, -> (*, **) { raise SourceArchive::Failure, "why" }) do
      assert_equal "why", assert_raises(IosBuild::Failure) { ios_build.fetch }.message
    end
  end
end
