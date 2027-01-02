# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/android_build"
require_relative "../../tasks/android_ndk"
require_relative "../../tasks/android_player_app"
require_relative "../../tasks/engine_sources"
require_relative "../../tasks/phone_gem"
require_relative "../../tasks/phone_notices"

# The tasks of tasks/android.rake, with what they build stood in for.
class AndroidTasksTest < Minitest::Test
  include TreeHelper
  include RakeFile

  rake_file "tasks/android.rake"

  LIST = "ext/lota/engine/sources_android.cmake"

  # An object that notes each call of +methods+ in +calls+, and raises
  # +failure+ from the one named +at+.
  def noting(*methods, calls:, failure: nil, at: nil)
    Object.new.tap do |object|
      methods.each do |name|
        object.define_singleton_method(name) do |*arguments|
          calls << [name, *arguments]
          raise failure if name == at
        end
      end
    end
  end

  # Runs the block while the dependencies' build is one that notes its
  # calls.
  def building(failure: nil, at: nil, &)
    calls = @calls = []
    build = noting(:fetch, :build, calls:, failure:, at:)
    replacing(ANDROID_BUILD, :fetch, -> { build.fetch }) { replacing(ANDROID_BUILD, :build, -> { build.build }, &) }
  end

  def test_deps_fetches_the_sources_and_then_builds_them
    building { run_task("android:deps") }

    assert_equal [[:fetch], [:build]], @calls
  end

  def test_deps_says_why_the_build_or_a_download_failed
    building(failure: AndroidBuild::Failure.new("no NDK"), at: :build) do
      assert_equal "❌ no NDK\n", abort_of("android:deps")
    end
    building(failure: SourceArchive::Failure.new("no network"), at: :fetch) do
      assert_equal "❌ no network\n", abort_of("android:deps")
    end
  end

  # Runs the block while installing the NDK runs what the block of +install+
  # runs.
  def installing(install, &)
    replacing(AndroidNdk, :new, -> (run:) { Data.define(:run, :install_with) { def install = install_with.(run) }.new(run, install) }, &)
  end

  def test_ndk_installs_with_rakes_sh_and_prints_where_it_is
    installing(-> (run) { run.("unzip", "-q", "a.zip"); "/the/ndk" }) do
      out, = run_task("android:ndk")

      assert_equal "ANDROID_NDK_ROOT=/the/ndk\n", out
    end

    assert_equal [["unzip", "-q", "a.zip"]], commands
  end

  def test_ndk_says_why_it_could_not_install
    [AndroidNdk::Failure, SourceArchive::Failure].each do |failure|
      installing(-> (_) { raise failure, "no" }) { assert_equal "❌ no\n", abort_of("android:ndk") }
    end
  end

  # Runs the block with notices that note their calls, and raise +failure+
  # as they fetch.
  def noticing(failure: nil, &)
    calls = @noticed = []
    notices = Object.new
    notices.define_singleton_method(:fetch) { failure ? raise(failure) : calls << [:fetch] }
    notices.define_singleton_method(:write) { |project| calls << [:write, project]; File.join(project, "NOTICES.txt") }
    replacing(Licensing, :load, -> (path) { "the record at #{path}" }) do
      replacing(PhoneNotices, :new, -> (**asked) { calls << asked; notices }, &)
    end
  end

  def test_notices_fetches_the_sources_and_writes_them_into_the_project
    in_tree do |project|
      noticing do
        out, = run_task("android:notices", project)

        assert_equal "✅ Wrote #{File.join(project, 'NOTICES.txt')}\n", out
      end

      assert_equal [
        { licensing: "the record at ext/lota/licenses.rb", phone: "Android", root: "." },
        [:fetch],
        [:write, project],
], @noticed
    end
  end

  def test_notices_needs_a_projects_folder
    assert_equal "❌ Name the phone project: rake android:notices[PROJECT]\n", abort_of("android:notices")
    assert_equal "❌ no/such is not a folder\n", abort_of("android:notices", "no/such")
  end

  def test_notices_says_why_it_could_not_write_them
    in_tree do |project|
      [Licensing::Invalid, Licensing::Unrecorded, SourceArchive::Failure].each do |failure|
        noticing(failure: failure.new("why")) { assert_equal "❌ why\n", abort_of("android:notices", project) }
      end
    end
  end

  # Runs the block while Lota's gem and app are stand-ins: the app's project
  # is +project+, and its build runs one command in it.
  def with_an_app(project, failure: nil, &)
    calls = @calls = []
    gem = Object.new
    gem.define_singleton_method(:build) { calls << [:gem] }
    gem.define_singleton_method(:folder) { "the/gem" }
    app = Object.new
    app.define_singleton_method(:write) { failure ? raise(failure) : calls << [:write] }
    app.define_singleton_method(:project) { project }
    app.define_singleton_method(:build) do |&run|
      calls << [:built, run.(project, %w[bundle install])]
      %w[debug.apk release.apk]
    end
    replacing(PhoneGem, :new, -> (**asked) { calls << asked; gem }) do
      replacing(AndroidPlayerApp, :new, -> (**asked) { calls << asked; app }) do
        replacing(Gem::Specification, :find_by_name, -> (name) { Data.define(:gem_dir).new("gems/#{name}") }) do
          replacing(RakeFile::MAIN, :system, -> (*command, chdir:) { calls << [:system, chdir, *command]; true }, &)
        end
      end
    end
  end

  def test_player_builds_the_gem_then_the_app_with_its_notices
    in_tree do |project|
      noticing do
        with_an_app(project) do
          out, = run_task("android:player")

          assert_equal "✅ Wrote #{File.join(project, 'NOTICES.txt')}\n✅ Built debug.apk and release.apk\n", out
        end
      end

      assert_equal [
        { root: Dir.pwd, out: "tmp/phone" },
        [:gem],
        {
        root: Dir.pwd,
        gem_folder: "the/gem",
        out: "dist/android-player",
        version: Lota::VERSION,
        rice: "gems/rice",
},
        [:write],
        [:system, project, "bundle", "install"],
        [:built, true],
], @calls
      assert_includes @noticed, [:write, project]
    end
  end

  def test_player_builds_into_the_folder_it_is_given
    in_tree do |project|
      noticing { with_an_app(project) { run_task("android:player", "elsewhere") } }

      assert_equal "elsewhere", @calls[2].fetch(:out)
    end
  end

  def test_player_says_why_the_gem_or_the_app_could_not_be_built
    [AndroidPlayerApp::Failure, PhoneGem::Failure].each do |failure|
      with_an_app("unused", failure: failure.new("why")) { assert_equal "❌ why\n", abort_of("android:player") }
    end
  end

  # Runs the block with the NDK's variables as +ndk+ has them, and with
  # engine sources that note their calls and have +problems+.
  def listing(ndk: { "ANDROID_NDK_ROOT" => "/ndk" }, problems: [], &)
    calls = @calls = []
    sources = Object.new
    sources.define_singleton_method(:write) { |path| calls << [:write, path] }
    sources.define_singleton_method(:problems) { |path| calls << [:problems, path]; problems }
    with_environment({ "ANDROID_NDK_ROOT" => nil, "ANDROID_NDK_HOME" => nil }.merge(ndk)) do
      replacing(RakeFile::MAIN, :`, -> (command) { calls << command; "abc123\n" }) do
        replacing(EngineSources, :new, -> (**asked) { calls << asked; sources }, &)
      end
    end
  end

  def with_environment(changed)
    previous = changed.to_h { |name, _| [name, ENV.fetch(name, nil)] }
    changed.each { |name, value| ENV[name] = value }
    yield
  ensure
    previous.each { |name, value| ENV[name] = value }
  end

  def test_sources_writes_the_list_that_the_ndk_evaluates_from_vendor_love
    listing do
      out, = run_task("android:sources")

      assert_equal "✅ Wrote #{LIST}\n", out
    end

    assert_equal [
      "git -C vendor/love rev-parse HEAD",
      {
      source: "vendor/love",
      build: "tmp/engine/sources/android",
      cmake_args: EngineSources.cmake_args("android", ndk: "/ndk"),
      label: EngineSources.label("abc123", "android"),
},
      [:write, LIST],
], @calls
  end

  def test_sources_takes_the_ndk_from_android_ndk_home_too
    listing(ndk: { "ANDROID_NDK_HOME" => "/home/ndk" }) { run_task("android:sources") }

    assert_equal EngineSources.cmake_args("android", ndk: "/home/ndk"), @calls[1].fetch(:cmake_args)
  end

  def test_sources_needs_the_ndk
    listing(ndk: {}) { assert_equal "❌ Set ANDROID_NDK_ROOT to the NDK\n", abort_of("android:sources") }
  end

  def test_sources_check_passes_a_list_that_matches
    listing do
      out, = run_task("android:sources:check")

      assert_equal "✅ #{LIST} matches vendor/love\n", out
    end

    assert_includes @calls, [:problems, LIST]
  end

  def test_sources_check_fails_with_each_difference
    listing(problems: ["a.cpp is missing", "b.cpp is extra"]) do
      said = abort_of("android:sources:check")

      assert_includes said, "❌ #{LIST} does not match vendor/love:\n  a.cpp is missing\n  b.cpp is extra\n\n"
      assert_includes said, "run `bundle exec rake android:sources` to regenerate it."
    end
  end
end
