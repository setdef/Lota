# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/android_ndk"

# AndroidNdk (rake android:ndk) unpacks Linux's NDK. The download and unzip
# are stood in for.
class AndroidNdkTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  FOLDER = "tmp/android/ndk/android-ndk-r30"

  # Runs the block in an empty folder, where fetching an archive only notes
  # what it was asked for.
  def in_checkout
    fetched = @fetched = []
    archive = Data.define(:source, :root, :fetched) { def fetch = fetched << [source, root] }
    replacing(SourceArchive, :new, -> (source, root:) { archive.new(source, root, fetched) }) do
      in_tree { |root| Dir.chdir(root) { yield root } }
    end
  end

  def install(platform: "x86_64-linux")
    ran = @ran = []
    AndroidNdk.new(run: -> (*command) { ran << command }, platform:).install
  end

  def test_the_ndk_is_fetched_and_unpacked_in_place_of_what_was_there
    in_checkout do |root|
      stale = write(root, "tmp/android/ndk/android-ndk-r29/source.properties")

      assert_equal File.join(root, FOLDER), install
      refute_path_exists stale
      assert_equal [[AndroidBuild::NDK, "."]], @fetched
      assert_equal [
[
  "unzip",
  "-q",
  "vendor/sources/android/android-ndk-r30-linux.zip",
  "-d",
  File.join(root, "tmp/android/ndk"),
],
], @ran
      assert_path_exists File.join(root, "tmp/android/ndk")
    end
  end

  def test_an_unpacked_ndk_is_left_as_it_is
    in_checkout do |root|
      write(root, "#{FOLDER}/source.properties")

      assert_equal File.join(root, FOLDER), install
      assert_empty @fetched
      assert_empty @ran
    end
  end

  def test_a_computer_other_than_x86_64_linux_is_refused
    in_checkout do
      error = assert_raises(AndroidNdk::Failure) { install(platform: "arm64-darwin25") }

      assert_equal "rake android:ndk installs Linux's NDK; elsewhere use sdkmanager \"ndk;30.0.16248370\"", error.message
      assert_empty @fetched
    end
  end
end
