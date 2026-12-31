# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../engine_helper"
require_relative "../replaced_method"
require_relative "../lovetest/lovetest_skips"
require_relative "rake_application"
require_relative "../../tasks/windows_desktop"

# Loads the repository's Rakefile and runs the engine and C++ tasks that
# finish in seconds against the real tree. The engine build itself is too
# slow for the unit suite; the default task runs it, and
# test/tasks/sanitized_suite_test.rb the sanitized one.
class RakeTasksTest < Minitest::Test
  include TreeHelper
  include RakeApplication
  include ReplacedMethod

  # What runs the Rakefile's top level, whose methods and whose sh and ruby
  # a task's block calls.
  MAIN = TOPLEVEL_BINDING.receiver

  # Runs a task again, even if it ran before, and returns its stdout. A
  # task that aborts, as a failed gate does, fails the test with what it
  # printed: abort raises SystemExit, which Minitest lets through to end
  # the whole run, and capture_io would keep the message it printed.
  def invoke(name)
    task = Rake::Task[name].tap(&:reenable)
    exited = nil
    out, err = capture_io do
      task.invoke
    rescue SystemExit => e
      exited = e
    end
    flunk "rake #{name} exited with status #{exited.status}:\n#{out}#{err}" if exited
    out
  end

  def prerequisites(name)
    Rake::Task[name].prerequisites
  end

  # rake bench opens a window for each of dozens of runs, so the gate
  # never runs it; it builds what it runs, Lota and the reference love.
  # What the gate runs, as default runs it (tasks/gate.rake): what it
  # prepares, in order, then the tasks of each check, lane by lane.
  def gate_tasks = GATE_PREPARE + GATE_LANES.flatten.flat_map(&:tasks)

  # CMake's generators run as many jobs as they like, Ninja one more than
  # the cores, whatever else shares them, so loading the tasks tells
  # CMake's builds how many to run (tasks/jobs.rake). It loads them in a
  # process of its own, since this one's rake set the variable already.
  def test_cmakes_builds_run_as_many_jobs_as_lota_jobs_says
    script = <<~RUBY
      require "rake"
      Rake.application.init("rake", ["--rakefile", #{File.join(ROOT, 'Rakefile').inspect}])
      Rake.application.load_rakefile
      print "CMAKE=" + ENV.fetch("CMAKE_BUILD_PARALLEL_LEVEL", "unset")
    RUBY
    environment = { "LOTA_JOBS" => "3", "CMAKE_BUILD_PARALLEL_LEVEL" => nil }
    output, error, status = Open3.capture3(environment, RbConfig.ruby, "-e", script, chdir: ROOT)

    assert_predicate status, :success?, error
    assert_equal "3", output[/CMAKE=(\S*)/, 1], output
  end

  # A contributor asks it before choosing to run the Windows checks.
  def test_windows_affected_takes_a_range_of_commits
    assert_equal %i[range], Rake::Task["windows:affected"].arg_names
  end

  def test_default_task_is_the_gate
    assert_equal %w[gate], prerequisites("default")
  end

  # A new checkout on a headless machine has fetched nothing yet.
  def test_the_gate_fetches_what_vendor_sources_lacks_before_it_builds
    assert_equal "sources:fetch", GATE_PREPARE.first
  end

  def test_bench_is_not_part_of_the_gate_and_builds_both_engines
    assert_equal %w[compile reference:love], prerequisites("bench")
    refute_includes gate_tasks, "bench"
  end

  def test_default_task_builds_the_engine_and_runs_every_cpp_gate
    assert_includes gate_tasks, "engine"
    assert_includes gate_tasks, "cpp"
    assert_equal %w[cpp:format cpp:tidy], prerequisites("cpp")
  end

  def test_engine_checks_its_source_list_and_generated_bindings_before_building
    assert_equal %w[dependencies engine:sources:check bindings:check engine:configure], prerequisites("engine")
    assert_equal %w[engine:configure], prerequisites("cpp:tidy")
    assert_equal %w[engine:configure], prerequisites("cpp:tidy:platform")
  end

  # On Linux the engine links what love-appimage-source's Makefile builds
  # (tasks/linux_build.rb), again whenever the Makefile or the recipe
  # changes, and each configure waits for it; on macOS the dependencies
  # come built, from vendor/love-apple-dependencies.
  def test_on_linux_the_dependencies_build_before_the_engine_is_configured
    stamp = File.join(ROOT, "tmp/dependencies/dependencies.stamp")
    if ENGINE_PLATFORM == "linux"
      assert_equal [stamp], prerequisites("dependencies")
      assert_equal [File.join(ROOT, "vendor/love-appimage-source/Makefile"), "tasks/linux_build.rb"],
        prerequisites(stamp)
      assert_includes prerequisites(NATIVE_MAKEFILE), stamp
      assert_includes prerequisites("#{SANITIZED_EXT}/Makefile"), stamp
    else
      assert_empty prerequisites("dependencies")
      refute Rake::Task.task_defined?(stamp)
    end
  end

  # The precompiled gem installs in seconds, so the gate installs it and
  # runs a game from it, as CI does on a fresh runner.
  def test_default_task_checks_both_packages_last
    windowed = GATE_LANES.find { |lane| lane.any? { |check| check.tasks.include?("package:check") } }

    assert_equal %w[package:check package:install], windowed.last(2).flat_map(&:tasks)
  end

  # The parity harness runs in the gate, as its shards, against the
  # reference love built from vendor/love and Lota compiled from this tree.
  def test_default_task_runs_the_parity_harness_after_compiling
    PARITY_SHARDS.each_key do |name|
      assert_includes gate_tasks, "test:shard:#{name}"
      assert_operator gate_tasks.index("compile"), :<, gate_tasks.index("test:shard:#{name}")
      assert_equal %w[compile reference:love], prerequisites("test:shard:#{name}")
    end
    assert_equal %w[compile reference:love], prerequisites("test:parity")
  end

  def test_the_reference_love_builds_from_vendor_love_into_tmp
    assert_equal File.join(ROOT, "tmp/reference/src/love-macos/love.app/Contents/MacOS/love"),
      REFERENCE_LOVE.executable
    assert_equal File.join(ROOT, "tmp/dependencies/installdir/bin/love"), LINUX_BUILD.executable
  end

  # Every shard, test:ruby's and test:parity's, compiles first, but the
  # unit tests', which need nothing built.
  def test_default_task_compiles_before_it_tests
    shards = gate_tasks.grep(/\Atest:shard:/) - %w[test:shard:unit]

    assert_includes gate_tasks, "test:shard:unit"
    assert_includes shards, "test:shard:gravity_wars"
    shards.each { |shard| assert_operator gate_tasks.index("compile"), :<, gate_tasks.index(shard) }
    shards.each { |shard| assert_equal "compile", prerequisites(shard).first, shard }
    assert_equal %w[test:ruby], prerequisites("test")
  end

  def test_the_gate_runs_every_shard
    names = (RUBY_SHARDS.keys + PARITY_SHARDS.keys).map { |name| "test:shard:#{name}" }
    assert_equal names.sort, gate_tasks.grep(/\Atest:shard:/).sort
  end

  # The checks that open windows, which on Linux need a display of their
  # lane's own.
  WINDOWED = %w[
    test:shard:rake_tasks
    package:check
    package:install
    test:shard:native
    test:shard:gravity_wars
    test:shard:parity
    test:shard:flash_blip_menus
    test:quick:sanitized
    test:quick:native
    test:quick:parity
  ].freeze

  # The displays CI's Linux gate starts, one for each lane that opens
  # windows, in order.
  def ci_displays
    File.read(File.join(ROOT, ".github/workflows/ci.yml"))[/^\s*LOTA_GATE_DISPLAYS: "([^"]*)"/, 1].split
  end

  # Every lane whose checks open windows, in the gate and the quick
  # gate, comes before the lanes CI starts no display for, and no check of
  # the lanes after them opens any.
  def test_only_the_lanes_with_a_display_open_windows
    [GATE_LANES, QUICK_LANES].each do |lanes|
      windowed = lanes.map { |lane| lane.flat_map(&:tasks).intersect?(WINDOWED) }

      assert_operator windowed.count(true), :<=, ci_displays.size, lanes.inspect
      assert_equal windowed.sort_by { |open| open ? 0 : 1 }, windowed, lanes.inspect
    end
  end

  # The quick gate runs a part of every kind of check the gate runs, its
  # lanes that open windows first.
  def test_the_quick_gate_runs_the_fast_checks_and_a_part_of_the_slow_ones
    lanes = [
      %w[test:quick:sanitized package:check],
      %w[test:quick:native],
      %w[test:quick:parity],
      %w[test:shard:unit test:quick:tasks],
      %w[test:quick:generator],
      %w[cpp:format cpp:tidy:platform lint steep],
    ]

    assert_equal lanes, QUICK_LANES.map { |lane| lane.flat_map(&:tasks) }
    lanes.flatten.each { |name| assert Rake::Task.task_defined?(name), name }
    assert_equal %w[compile reference:love], prerequisites("test:quick:parity")
    assert_equal %w[compile compile:sanitized], prerequisites("test:quick:sanitized")
    assert_empty QUICK_SANITIZED - Dir.chdir(ROOT) { Dir[*TEST_SUITES.fetch(:native)] }
  end

  # The quick gate builds the sanitized tree before its lanes, as it
  # builds the engine, so no lane's budget pays for what ccache missed;
  # the gate's lanes build it in the test that runs the sanitized suite.
  def test_the_quick_gate_builds_the_sanitized_tree_before_its_lanes_and_the_gate_does_not
    assert_equal [*GATE_PREPARE, "compile:sanitized"], QUICK_PREPARE
    refute_includes GATE_PREPARE, "compile:sanitized"
  end

  # The tests the quick gate leaves out are named, so a test renamed or removed
  # must leave its name behind here, or the slow test it was would come
  # back into the tier unnoticed: every name is a test Minitest would run.
  def test_every_test_the_quick_gate_leaves_out_or_keeps_is_one_minitest_runs
    files = Dir.chdir(ROOT) { Dir[*TEST_SUITES.values_at(:ruby, :parity).flatten].map { |path| File.expand_path(path) } }
    lister = <<~RUBY
      require "minitest"
      def Minitest.autorun = nil
      ARGV.each { |path| require path }
      Minitest.seed = 0
      Minitest::Runnable.runnables.each { |runnable| runnable.runnable_methods.each { |name| puts "\#{runnable}#\#{name}" } }
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-I#{File.join(ROOT, 'lib')}", "-I#{File.join(ROOT, 'test')}",
      "-e", lister, *files, chdir: ROOT)
    assert status.success?, output
    tests = output.lines(chomp: true)

    (QUICK_LEAVES_OUT + QUICK_KEEPS).each do |name|
      if name.include?("#")
        assert_includes tests, name
      else
        assert tests.any? { |test| test.start_with?("#{name}#") }, "no tests of #{name}"
      end
    end
  end

  # Likewise the tests that need the desktop to themselves on Windows and on
  # macOS (tasks/windows_desktop.rb and tasks/mac_desktop.rb): a test renamed or removed must leave its
  # name behind, or it would come back into the checks before a push, and
  # each is one its group's file runs, as the Windows checks run that file
  # alone for it.
  def test_every_test_of_the_desktop_sets_is_one_its_file_runs
    [*WindowsDesktop::GROUPS, *MacDesktop::GROUPS].group_by(&:file).each do |file, groups|
      tests = minitest_runs([file])

      groups.flat_map(&:tests).each { |name| assert_includes tests, name, file }
    end
  end

  # Each test, as "Class#test", that Minitest would run of +files+.
  def minitest_runs(files)
    lister = <<~RUBY
      require "minitest"
      def Minitest.autorun = nil
      ARGV.each { |path| require path }
      Minitest.seed = 0
      Minitest::Runnable.runnables.each { |runnable| runnable.runnable_methods.each { |name| puts "\#{runnable}#\#{name}" } }
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-I#{File.join(ROOT, 'lib')}", "-I#{File.join(ROOT, 'test')}",
      "-e", lister, *files.map { |path| File.expand_path(path, ROOT) }, chdir: ROOT)
    assert status.success?, output
    output.lines(chomp: true)
  end

  # The pattern leaves out a test it names, every test of a class it
  # names but those it keeps, and nothing else.
  def test_the_quick_gate_excludes_the_slow_tests_and_keeps_the_rest
    pattern = Regexp.new(QUICK_EXCLUDE[%r{\A/(.*)/\z}, 1])

    assert_match pattern, "SanitizedSuiteTest#test_the_native_suite_passes_under_the_sanitizers"
    assert_match pattern, "GravityWarsTest#test_the_translation_matches_love_frame_by_frame"
    refute_match pattern, "ArkanoidTest#test_1_01_theballthebricktheplatform_matches_love_frame_by_frame"
    refute_match pattern, "RakeTasksTest#test_default_task_is_the_gate"
    refute_match pattern, "test_the_native_suite_passes_under_the_sanitizers"
  end

  # red_before_green checks the parity harness's unit tests with
  # test:ruby's, but neither its games nor the sanitized suite, which
  # need the reference love or the sanitized build.
  def test_red_before_green_checks_the_parity_units_but_not_the_games
    suites = Dir.chdir(ROOT) { Dir[*red_before_green_suites] }

    assert_includes suites, "test/parity/run_test.rb"
    assert_includes suites, "test/parity/mismatch_message_test.rb"
    assert_includes suites, "test/tasks/red_before_green_test.rb"
    refute_includes suites, "test/parity/gravity_wars_test.rb"
    refute_includes suites, "test/sanitizers/sanitizer_test.rb"
    assert_empty PARITY_UNITS - Dir.chdir(ROOT) { Dir[*TEST_SUITES.fetch(:parity)] }
  end

  # The engine tree is configured only through extconf.rb, which
  # rake-compiler reruns when extconf.rb changes.
  def test_configuring_the_engine_runs_extconf
    assert_equal [NATIVE_MAKEFILE], prerequisites("engine:configure")
    assert_includes prerequisites(NATIVE_MAKEFILE), "ext/lota/extconf.rb"
    assert_equal "tmp/#{RUBY_PLATFORM}/lota/native/#{RUBY_VERSION}/Makefile", NATIVE_MAKEFILE
  end

  # Both Makefiles are configured again when another Ruby runs rake, even
  # one of the same version, whose build folder is the same, or another
  # cmake or ninja (ToolStamp).
  def test_the_extensions_are_configured_again_for_another_ruby_cmake_or_ninja
    stamp = File.join(ROOT, "tmp", ToolStamp::FILE)
    assert_includes prerequisites(NATIVE_MAKEFILE), stamp
    assert_includes prerequisites("#{SANITIZED_EXT}/Makefile"), stamp
    assert_equal ToolStamp.describe(ruby: RbConfig.ruby, which: Executable.method(:find)), File.read(stamp)
    assert_includes File.read(stamp), "\nninja #{Executable.find('ninja')}\n"
  end

  def test_compile_always_lets_cmake_decide_what_to_rebuild
    bundle = Rake::Task["tmp/#{RUBY_PLATFORM}/lota/native/#{RUBY_VERSION}/lota/native.#{RbConfig::CONFIG['DLEXT']}"]

    assert_includes bundle.prerequisites, "compile:cmake"
    assert_predicate bundle, :needed?
  end

  # CI's delivery job runs on a runner with the gem the gate job built and
  # no engine build, so delivering builds nothing.
  def test_delivering_a_built_gem_builds_nothing
    assert_empty prerequisites("package:deliver")
  end

  # The installed gem runs Lövetest's translated
  # love.test.graphics.clear, among the rest, and every test it runs passes.
  def test_delivery_runs_lovetest_from_the_installed_gem
    lovetest = packages.first.games.find { |game| game.folder == "test/lovetest/game" }

    assert_equal ["minitest"], lovetest.gems
    assert_equal 0, lovetest.status
    # What the window game, run first, printed of a machine with GLSL 4
    # and no sensor, from which Lövetest's expected output is made.
    output = lovetest.expected("a window" => "window 800x600\nglsl4 true\nsensors 0\n")
    runs = LovetestLua.tests.size
    skips = LovetestSkips.expected(env: ENV.to_h.merge(PackageCheck::SILENT)) + 3
    assert_match output, "love.conf\n.......S\n#{runs} runs, 2065 assertions, 0 failures, 0 errors, #{skips} skips\n"
    refute_match output, "love.conf\n........\n#{runs} runs, 2065 assertions, 0 failures, 0 errors, 0 skips\n"
    refute_match output, "love.conf\n0 runs, 0 assertions, 0 failures, 0 errors, 0 skips\n"
    refute_match output, "love.conf\n1 runs, 3 assertions, 1 failures, 0 errors, 0 skips\n"
    refute_match output, "love.conf\n#{runs - 1} runs, 2065 assertions, 0 failures, 0 errors, #{skips} skips\n"
  end

  def test_the_lint_gate_checks_the_workflows
    assert_includes prerequisites("lint:all"), "workflows"
  end

  # actionlint passes without shellcheck, so the task refuses to run
  # without it.
  def test_checking_the_workflows_needs_shellcheck
    path = ENV.fetch("PATH")
    ENV["PATH"] = File.join(ROOT, "no-such-directory")
    _, err = capture_io { assert_raises(SystemExit) { Rake::Task["lint:workflows"].tap(&:reenable).invoke } }

    assert_includes err, "lint:workflows needs shellcheck on PATH"
  ensure
    ENV["PATH"] = path
  end

  def test_the_lint_gate_checks_that_each_switched_off_check_has_its_alibi
    assert_includes prerequisites("lint:all"), "alibi"
  end

  def test_the_lint_gate_checks_that_each_doc_comment_is_on_a_signature
    assert_includes prerequisites("lint:all"), "conveyance"
  end

  def test_the_lint_gate_checks_how_files_relate
    assert_includes prerequisites("lint:all"), "crosslint"
  end

  def test_the_lint_gate_checks_what_cutter_releases_by
    assert_includes prerequisites("lint:all"), "cutter"
  end

  def test_what_loads_the_extension_compiles_it_first
    %w[test:ruby rbs:parity package:check package:install package:native].each do |name|
      assert_includes prerequisites(name), "compile", name
    end
    assert_equal %w[compile compile:sanitized], prerequisites("test:native")
    assert_equal ["#{SANITIZED_EXT}/Makefile"], prerequisites("compile:sanitized")
  end

  # The unit tests build nothing, and run under the guard that keeps them
  # unit tests (test/unit_guard.rb), as the gate's shard of them does.
  def test_the_unit_tier_builds_nothing_and_runs_under_its_guard
    %w[test:unit test:shard:unit].each { |name| assert_empty prerequisites(name), name }
    units = ObjectSpace.each_object(Minitest::TestTask).select { |task| task.name == :unit }

    assert_equal 2, units.size
    units.each { |task| assert_includes task.make_test_cmd, UNIT_PRELUDE }
    assert_equal UNIT_TESTS, RUBY_SHARDS.fetch(:unit)
  end

  # Every test task reads TEST as it runs, as Rake's own TestTask does and
  # Minitest's does not (tasks/test_files.rb).
  def test_every_test_task_runs_the_files_test_names
    tasks = ObjectSpace.each_object(Minitest::TestTask).to_a

    refute_empty tasks
    assert_empty tasks.reject { |task| task.is_a?(TestFiles::Task) }.map(&:name)
  end

  def test_engine_source_list_matches_vendor_love
    assert_includes invoke("engine:sources:check"), "✅ #{ENGINE_SOURCES_FILE} matches vendor/love"
  end

  # Each test writes its lists in a folder of its own, never the
  # checkout's: the gate's other lanes configure CMake from the checkout's
  # list as these run, and one that read it while a test had changed it
  # built an engine without the file the test left out.
  def test_regenerating_the_engine_source_lists_changes_nothing
    Dir.mktmpdir do |dir|
      ENGINE_SOURCE_LISTS.each do |file, sources|
        list = File.join(dir, file)
        sources.write(list)

        assert_equal File.read(File.join(ROOT, file)), File.read(list), "#{file} regenerates differently"
      end
    end
  end

  def test_engine_source_check_aborts_with_the_difference
    Dir.mktmpdir do |dir|
      list = File.join(dir, ENGINE_SOURCES_FILE)
      FileUtils.mkdir_p(File.dirname(list))
      committed = File.read(File.join(ROOT, ENGINE_SOURCES_FILE))
      File.write(list, committed.sub("\t${ENGINE_SOURCE_DIR}/src/common/Data.cpp\n", ""))

      _, err = capture_io { assert_raises(SystemExit) { EngineSources.check(list => ENGINE_SOURCES) } }
      assert_includes err, "❌ #{list} does not match vendor/love:\n" \
        "  + \t${ENGINE_SOURCE_DIR}/src/common/Data.cpp\n"
      assert_includes err, "run `bundle exec rake engine:sources` to regenerate it"
    end
  end

  # The gate's cpp check runs cpp:format and cpp:tidy on
  # the repository (test_default_task_builds_the_engine_and_runs_every_cpp_gate),
  # so the tests do not run them on it again: they prove each task checks
  # every C++ file under ext with Lota's own settings, and fails the gate
  # on a file it finds a problem in. test/tasks/cpp_gates_test.rb proves
  # each check, with those settings, finds the problems it is for.
  def test_the_cpp_gates_check_every_file_under_ext_with_lotas_settings
    format = cpp_format
    tidy = cpp_tidy

    assert_equal CPP_FILES.all, format.files
    assert_includes format.files, File.join(ROOT, "ext/lota/native/binding.hpp")
    assert_equal File.join(ROOT, "ext/.clang-format"), format.style
    assert_equal CPP_FILES.sources, tidy.files
    assert_includes tidy.files, File.join(ROOT, "ext/lota/native_test/native_test.cpp")
    assert_equal File.join(ROOT, "ext/.clang-tidy"), tidy.config
    assert_equal File.expand_path(ENGINE.compile_commands), tidy.compile_commands
    assert_equal File.join(ROOT, "ext"), tidy.headers
  end

  # The quick gate's clang-tidy reads the sources only this platform
  # compiles, which no gate on another platform reads, with the gate's
  # settings: on macOS its Objective-C++, on Linux the sources named for
  # Linux.
  def test_the_pre_push_tidy_checks_the_sources_only_this_platform_compiles
    tidy = cpp_tidy_platform
    own = RUBY_PLATFORM.include?("darwin") ? "dialogs.mm" : "answer_dialogs_linux.cpp"

    assert_equal CPP_FILES.own_sources, tidy.files
    assert_includes tidy.files, File.join(ROOT, "ext/lota/native_test", own)
    refute_includes tidy.files, File.join(ROOT, "ext/lota/native_test/native_test.cpp")
    assert_equal File.join(ROOT, "ext/.clang-tidy"), tidy.config
    assert_equal File.expand_path(ENGINE.compile_commands), tidy.compile_commands
  end

  def test_a_cpp_gate_task_fails_the_gate_on_a_file_with_a_problem
    in_tree do |root|
      system("git", "init", "--quiet", root, exception: true)
      write(root, "ext/bad.cpp", "int  main( ){return 0;}\n")
      system("git", "-C", root, "add", "ext/bad.cpp", exception: true)

      _, err = capture_io do
        error = assert_raises(SystemExit) { cpp_format(CppGates::Files.new(root:)).check.conclude("cpp:format") }
        refute_predicate error, :success?
      end
      assert_includes err, "❌ cpp:format failed:\n"
      assert_includes err, "bad.cpp"
    end
  end

  def test_a_task_that_aborts_fails_the_test_with_what_it_printed
    Rake::Task.define_task("rake_tasks_test:abort") do
      puts "checked 1 file"
      abort "❌ rake_tasks_test:abort failed:\next/bad.cpp:1: error"
    end

    failure = assert_raises(Minitest::Assertion) { invoke("rake_tasks_test:abort") }
    assert_includes failure.message, "rake rake_tasks_test:abort exited with status 1:\nchecked 1 file\n"
    assert_includes failure.message, "❌ rake_tasks_test:abort failed:\next/bad.cpp:1: error"
  end

  # Runs +name+'s own actions, without its prerequisites, and answers each
  # command they would have run with sh or ruby, having run none, with the
  # block each gave.
  def commands_of(name, &)
    commands = []
    record = -> (*command, **options, &check) { commands << [command, options, check] }
    replacing(MAIN, :sh, record) do
      replacing(MAIN, :ruby, record) { Rake::Task[name].execute }
    end
    commands
  end

  # Another lane of the gate builds tmp/engine/build as test:native builds
  # its own tree, so the sanitized extension has a folder and a build of its
  # own.
  def test_the_sanitized_extension_is_configured_by_extconf_in_a_tree_of_its_own
    command, options = commands_of("#{SANITIZED_EXT}/Makefile").fetch(0)

    build = File.join(ROOT, "tmp/sanitize/build")
    configure = ["--with-cmake-build-dir=#{build}", "--enable-native-test", "--enable-sanitizers"]

    assert_equal [File.join(ROOT, "ext/lota/extconf.rb"), *configure], command
    assert_equal({ chdir: SANITIZED_EXT }, options)
  end

  def test_the_sanitized_extension_is_built_by_make_where_it_was_configured
    assert_equal [[["make"], { chdir: SANITIZED_EXT }]], commands_of("compile:sanitized").map { |command| command.first(2) }
  end

  # A sanitized run that fails fails the task, so a memory fault stops the
  # gate.
  def test_the_sanitized_runs_fail_their_task_when_their_tests_fail
    failed = Struct.new(:success?, :exitstatus, :termsig).new(false, 1, nil)
    {
      "test:native" => "test/sanitizers/sanitizer_test.rb",
      "test:quick:sanitized" => QUICK_SANITIZED.first,
    }.each do |name, file|
      replacing(SANITIZED, :command, -> (files, load_path:) { [{}, "ruby", *load_path, *files] }) do
        command, _, check = commands_of(name).fetch(0)

        assert_includes command, file, name
        assert_equal ["lib", "test"], command[2, 2], name
        error = assert_raises(RuntimeError) { check.call(false, failed) }
        assert_includes error.message, "Command failed with status (1)", name
      end
    end
  end

  # The gate's cpp:format checks the checkout's own layout, so this rewrites
  # a tree of its own: a test that rewrote the checkout's C++ would change a
  # contributor's unfinished work.
  def test_format_fix_rewrites_the_files_the_format_check_reads
    in_tree do |root|
      file = write(root, "ext/bad.cpp", "int  main( ){return 0;}\n")
      tree = CppGates::Format.new(files: [file], style: File.join(ROOT, "ext/.clang-format"))

      replacing(MAIN, :cpp_format, -> { tree }) do
        assert_match(/✅ cpp:format:fix: 1 files, no problems/, invoke("cpp:format:fix"))
      end

      assert_equal "int main() { return 0; }\n", File.read(file)
    end
  end

  def test_a_failed_cpp_gate_aborts_with_its_problems
    result = CppGates::Result.new(checked: 1, problems: ["ext/bad.cpp:1: error"])

    _, err = capture_io do
      error = assert_raises(SystemExit) { result.conclude("cpp:probe") }
      refute_predicate error, :success?
    end
    assert_includes err, "❌ cpp:probe failed:\next/bad.cpp:1: error"
  end
end
