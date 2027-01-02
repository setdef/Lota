# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "rake_application"
require_relative "rake_file"
require_relative "../../tasks/fuser_app"

# The tasks that build and package Lota, with stand-ins for what they build.
# They need constants of several Rake files, so the whole Rakefile is loaded.
class BuildTasksTest < Minitest::Test
  include RakeFile

  def application = RakeApplication.application

  # An object that answers +methods+, by name, with their values, noting
  # each call in +calls+, and raises an answer that is an error.
  def standing_in(**methods)
    calls = @calls = []
    Object.new.tap do |object|
      methods.each do |name, answer|
        object.define_singleton_method(name) do |*arguments|
          calls << [name, *arguments]
          answer.is_a?(Exception) ? raise(answer) : answer
        end
      end
    end
  end

  def test_sources_fetch_downloads_the_gems_archives_for_this_platform
    asked = nil
    downloads = standing_in(fetch: nil)
    replacing(SourceDownloads, :new, -> (sources, **options) { asked = [sources, options]; downloads }) { run_task("sources:fetch") }
    sources, options = asked

    assert_includes sources.map(&:path), "vendor/sources/openal-soft-1.24.3.tar.bz2"
    assert_equal [ENGINE_PLATFORM, WINDOWS_BUILD], options.values_at(:platform, :windows_build)
    assert_equal Dir.pwd, @calls.dig(0, 1)
    assert_instance_of LinuxBuild, options.fetch(:linux_build).call("the/cache")
  end

  def test_sources_fetch_says_why_a_download_failed
    [SourceArchive::Failure, LinuxBuild::Failure, WindowsBuild::Failure].each do |failure|
      downloads = standing_in(fetch: failure.new("why"))
      replacing(SourceDownloads, :new, -> (*, **) { downloads }) { assert_equal "❌ why\n", abort_of("sources:fetch") }
    end
  end

  def test_the_dependencies_build_or_say_why_not
    build_dependencies(standing_in(dependencies: nil))

    assert_equal [[:dependencies]], @calls
    [LinuxBuild::Failure, WindowsBuild::Failure].each do |failure|
      _, err = capture_io { assert_raises(SystemExit) { build_dependencies(standing_in(dependencies: failure.new("why"))) } }

      assert_equal "❌ why\n", err
    end
  end

  def test_engine_builds_the_configured_tree
    built = []
    replacing(ENGINE, :build, -> { built << :engine }) { run_task("engine") }

    assert_equal [:engine], built
  end

  def test_engine_sources_writes_each_list
    written = []
    ENGINE_SOURCE_LISTS.each_value.reduce(-> { run_task("engine:sources") }) do |run, sources|
      -> { replacing(sources, :write, -> (file) { written << file }, &run) }
    end.call => [out, _]

    assert_equal ENGINE_SOURCE_LISTS.keys, written
    assert_equal written.map { |file| "✅ Wrote #{file}\n" }.join, out
  end

  def test_each_cpp_check_concludes_by_its_name
    conclusion = CppGates::Result.new(checked: 2, problems: [])
    gate = standing_in(check: conclusion)
    { "cpp:format" => :cpp_format, "cpp:tidy" => :cpp_tidy, "cpp:tidy:platform" => :cpp_tidy_platform }.each do |name, check|
      replacing(RakeFile::MAIN, check, -> { gate }) do
        assert_equal "✅ #{name}: 2 files, no problems\n", run_task(name).first
      end
    end
  end

  def test_a_push_has_clang_tidy_read_everything_only_when_it_changes_what_it_reads
    tidied = []
    replacing(Rake::Task["cpp:tidy"], :invoke, -> { tidied << :all }) do
      replacing(PushCheck, :changes, -> (_, range) { [range] }) do
        assert_equal "cpp:tidy:pushed: the commits change nothing clang-tidy reads\n", run_task("cpp:tidy:pushed", "README.md").first
        assert_empty tidied
        run_task("cpp:tidy:pushed", "ext/.clang-tidy")
      end
    end

    assert_equal [:all], tidied
  end

  def test_the_reference_love_is_built_as_each_platforms_ci_builds_it
    replacing(LINUX_BUILD, :love, -> (source) { "Linux's from #{source}" }) do
      replacing(REFERENCE_LOVE, :build, -> { "macOS's" }) do
        assert_equal "Linux's from vendor/love", build_reference_love("linux")
        assert_equal "macOS's", build_reference_love("macos")
      end
    end
  end

  # Runs the block, and puts LOTA_REFERENCE_LOVE back.
  def with_reference(love)
    previous = ENV.fetch("LOTA_REFERENCE_LOVE", nil)
    ENV["LOTA_REFERENCE_LOVE"] = love
    yield
  ensure
    ENV["LOTA_REFERENCE_LOVE"] = previous
  end

  def test_reference_love_tells_the_harness_where_it_is_or_why_not
    with_reference(nil) do
      replacing(RakeFile::MAIN, :build_reference_love, -> { "the/love" }) { run_task("reference:love") }

      assert_equal "the/love", ENV.fetch("LOTA_REFERENCE_LOVE")
    end
    replacing(RakeFile::MAIN, :build_reference_love, -> { raise ReferenceLove::Failure, "why" }) do
      assert_equal "❌ why\n", abort_of("reference:love")
    end
  end

  def test_reference_lovetest_runs_loves_tests_in_it_or_says_why_not
    asked = nil
    with_reference("the/love") do
      suite = standing_in(run: nil)
      replacing(ReferenceLovetest, :new, -> (**options) { asked = options; suite }) { run_task("reference:lovetest") }
      failing = standing_in(run: ReferenceLovetest::Failure.new("why"))
      replacing(ReferenceLovetest, :new, -> (**) { failing }) { assert_equal "❌ why\n", abort_of("reference:lovetest") }
    end

    assert_equal({ love: "the/love", testing: "vendor/love/testing", root: "tmp/reference-lovetest" }, asked)
  end

  # Runs the block while the check of the packages is +check+.
  def packaging(check, &) = replacing(PackageCheck, :new, -> (**) { check }, &)

  def test_package_check_runs_the_fast_checks_or_says_why_they_fail
    packaging(standing_in(fast: nil)) { run_task("package:check") }

    assert_equal [[:fast]], @calls
    packaging(standing_in(fast: PackageCheck::Failure.new("why"))) { assert_equal "❌ why\n", abort_of("package:check") }
  end

  def test_package_install_delivers_the_gem_it_builds
    replacing(RakeFile::MAIN, :build_native_package, -> { "pkg/lota.gem" }) do
      packaging(standing_in(deliver: nil)) { run_task("package:install") }

      assert_equal [[:deliver, ["pkg/lota.gem"]]], @calls
      assert_equal "✅ Built pkg/lota.gem\n", run_task("package:native").first
    end
  end

  def test_package_deliver_delivers_the_gems_it_is_given_or_says_why_not
    packaging(standing_in(deliver: nil)) { run_task("package:deliver", "a.gem", "b.gem") }

    assert_equal [[:deliver, %w[a.gem b.gem]]], @calls
    packaging(standing_in(deliver: PackageCheck::Failure.new("why"))) do
      assert_equal "❌ why\n", abort_of("package:deliver", "a.gem")
    end
  end

  def test_the_native_gem_is_built_in_tmp_and_copied_into_pkg
    Dir.mktmpdir do |root|
      Dir.chdir(root) do
        File.write("lota.gem", "the gem")
        gem = standing_in(build: "lota.gem")
        replacing(RakeFile::MAIN, :native_gem, -> { gem }) { assert_equal "pkg/lota.gem", RakeFile::MAIN.__send__(:build_native_package) }

        assert_equal [[:build, File.expand_path("tmp/native_gem")]], @calls
        assert_equal "the gem", File.read("pkg/lota.gem")
      end
    end
  end

  # Runs the block while the app's build is +app+.
  def fusing(app, &)
    asked = @asked = []
    replacing(FuserApp, :new, -> (*arguments) { asked.concat(arguments); app }, &)
  end

  def test_fuser_ships_the_gem_it_is_given
    fusing(standing_in(call: nil)) { run_task("fuser", "pkg/lota.gem") }

    assert_equal [File.expand_path("pkg/lota.gem"), "dist/fuser"], @asked
    assert_equal [[:call]], @calls
  end

  def test_fuser_needs_a_gem_and_says_why_it_could_not_build
    assert_match(/\Arake fuser needs the Lota gem it ships/, abort_of("fuser"))
    fusing(standing_in(call: FuserApp::Error.new("why"))) do
      assert_equal "rake fuser: why\n", abort_of("fuser", "pkg/lota.gem")
    end
  end

  # Runs the block while a gate runs as +gate+ does.
  def gating(gate, &)
    asked = @asked = []
    replacing(Gate, :new, -> (**options) { asked << options; gate }, &)
  end

  GATE_SETTINGS = %w[LOTA_GATE_JOBS LOTA_GATE_DISPLAYS LOTA_GATE_LANE_TIMEOUT LOTA_GATE_HEARTBEAT].freeze

  # Runs the block with the gate's settings as +given+ has them, and the
  # rest unset, and puts them back.
  def with_settings(given = {})
    previous = GATE_SETTINGS.to_h { |name| [name, ENV.fetch(name, nil)] }
    ENV.update(GATE_SETTINGS.to_h { |name| [name, given[name]] })
    yield
  ensure
    ENV.update(previous)
  end

  # COVERAGE never starts here, since a start would delete what the tests
  # have recorded.
  def test_the_gate_records_coverage_and_checks_it_last
    started = []
    with_settings do
      gating(standing_in(run: nil)) do
        replacing(COVERAGE, :start, -> (environment) { started << environment }) { run_task("gate") }
      end
    end

    assert_equal [ENV], started
    assert_equal({
      prepared: GATE_PREPARE,
      lanes: GATE_LANES,
      last: [Gate::Check.of("coverage:check")],
      jobs: GATE_LANES.size,
      displays: [],
      lane_timeout: Gate::LANE_TIMEOUT.to_f,
      heartbeat: Gate::HEARTBEAT.to_f,
    }, @asked.first)
  end

  def test_the_quick_gate_takes_its_settings_from_the_environment
    given = GATE_SETTINGS.zip(["1", ":1 :2", "60", "5"]).to_h
    with_settings(given) { gating(standing_in(run: nil)) { run_task("quick_gate") } }
    options = @asked.first

    assert_equal [QUICK_PREPARE, QUICK_LANES, []], options.values_at(:prepared, :lanes, :last)
    assert_equal [1, %w[:1 :2], 60.0, 5.0], options.values_at(:jobs, :displays, :lane_timeout, :heartbeat)
  end

  def test_a_gate_prepares_by_running_tasks_and_says_what_failed
    gate = Object.new
    def gate.run
      yield "a:task"
      raise Gate::Failure, "why"
    end
    ran = []
    replacing(Rake::Task, :[], -> (name) { Data.define(:name, :ran) { def invoke = ran << name }.new(name, ran) }) do
      with_settings { gating(gate) { assert_match(/❌ why\n\z/, capture_io { assert_raises(SystemExit) { run_gate([]) } }.last) } }
    end

    assert_equal ["a:task"], ran
  end

  def test_the_smoke_tier_runs_what_the_commits_change_reach
    suite = standing_in(smoke_files: ["a_test.rb"])
    suite.define_singleton_method(:run) { |files, name:| @ran = [files, name] }
    replacing(RakeFile::MAIN, :at_once, -> { suite }) do
      replacing(PushCheck, :changes, -> (_, range) { [range] }) { run_task("test:smoke:built", "a..b") }
    end

    assert_equal [[:smoke_files, ["a..b"]]], @calls
    assert_equal [["a_test.rb"], "test:smoke"], suite.instance_variable_get(:@ran)
  end
end
