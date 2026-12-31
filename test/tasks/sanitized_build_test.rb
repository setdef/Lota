# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/sanitized_build"

class SanitizedBuildTest < Minitest::Test
  include TreeHelper

  parallelize_me!

  # The platform the tests run on, and so the one whose compiler they ask.
  PLATFORM = RUBY_PLATFORM.include?("linux") ? "linux" : "macos"

  # A build tree whose CMake cache names +compiler+.
  def tree(root, compiler)
    write(root, "build/CMakeCache.txt", "CMAKE_C_COMPILER:FILEPATH=/usr/bin/cc\nCMAKE_CXX_COMPILER:FILEPATH=#{compiler}\n")
    SanitizedBuild.new(build: File.join(root, "build"))
  end

  def test_lib_is_where_the_tree_writes_its_extensions
    in_tree do |root|
      assert_equal File.join(root, "build/lib"), tree(root, "/usr/bin/c++").lib
    end
  end

  def test_the_runtime_is_the_one_the_trees_compiler_links
    in_tree do |root|
      runtime = tree(root, "/usr/bin/c++").runtime

      assert_equal SanitizedBuild::RUNTIMES.fetch(PLATFORM), File.basename(runtime)
      assert_path_exists runtime
    end
  end

  # The options themselves, each platform's, are the next test's to pin;
  # this one checks the runtime this platform's real compiler names.
  def test_the_environment_inserts_the_runtime_with_rubys_options
    in_tree do |root|
      build = tree(root, "/usr/bin/c++")
      expected = if PLATFORM == "linux"
        cxx = Open3.capture2("/usr/bin/c++", "-print-file-name=libstdc++.so.6").first.strip
        {
"LD_PRELOAD" => "#{build.runtime} #{cxx}",
"ASAN_OPTIONS" => SanitizedBuild::OPTIONS.fetch(PLATFORM),
"RUBY_MN_THREADS" => "-1",
}
      else
        {
"DYLD_INSERT_LIBRARIES" => build.runtime,
"ASAN_OPTIONS" => SanitizedBuild::OPTIONS.fetch(PLATFORM),
"RUBY_MN_THREADS" => "-1",
}
      end

      assert_equal expected, build.environment
    end
  end

  # Each platform's runtime is the one its compiler names, and what loads
  # it first is its own dynamic linker's variable.
  def test_each_platform_asks_its_compiler_for_its_runtime_and_preloads_it
    in_tree do |root|
      echo = write(root, "bin/c++", "#!/bin/sh\necho \"#{root}/${1#-print-file-name=}\"\n")
      File.chmod(0o755, echo)
      write(root, "build/CMakeCache.txt", "CMAKE_CXX_COMPILER:FILEPATH=#{echo}\n")
      write(root, "libasan.so")
      write(root, "libstdc++.so.6")
      write(root, "libclang_rt.asan_osx_dynamic.dylib")

      linux = SanitizedBuild.new(build: File.join(root, "build"), platform: "linux")
      macos = SanitizedBuild.new(build: File.join(root, "build"), platform: "macos")
      assert_equal({
"LD_PRELOAD" => "#{root}/libasan.so #{root}/libstdc++.so.6",
"ASAN_OPTIONS" => "use_sigaltstack=0:detect_leaks=0",
"RUBY_MN_THREADS" => "-1",
}, linux.environment)
      assert_equal({
"DYLD_INSERT_LIBRARIES" => "#{root}/libclang_rt.asan_osx_dynamic.dylib",
"ASAN_OPTIONS" => "use_sigaltstack=0:strip_env=0:abort_on_error=0",
"RUBY_MN_THREADS" => "-1",
}, macos.environment)
    end
  end

  def test_an_unconfigured_tree_names_what_is_missing
    in_tree do |root|
      error = assert_raises(SanitizedBuild::Failure) { SanitizedBuild.new(build: File.join(root, "build")).runtime }
      assert_equal "#{root}/build/CMakeCache.txt is missing; configure the sanitized build first", error.message
    end
  end

  def test_a_cache_without_a_cxx_compiler_says_so
    in_tree do |root|
      write(root, "build/CMakeCache.txt", "CMAKE_C_COMPILER:FILEPATH=/usr/bin/cc\n")

      error = assert_raises(SanitizedBuild::Failure) { SanitizedBuild.new(build: File.join(root, "build")).compiler }
      assert_equal "#{root}/build/CMakeCache.txt names no C++ compiler", error.message
    end
  end

  # Clang prints the bare file name when it has no such runtime; a
  # compiler that fails is no better.
  def test_a_compiler_without_the_runtime_is_refused
    in_tree do |root|
      echo = write(root, "bin/c++", "#!/bin/sh\necho \"${1#-print-file-name=}\"\n")
      File.chmod(0o755, echo)

      error = assert_raises(SanitizedBuild::Failure) { tree(root, echo).runtime }
      assert_equal "#{echo} has no #{SanitizedBuild::RUNTIMES.fetch(PLATFORM)}", error.message
      assert_raises(SanitizedBuild::Failure) { tree(root, "/usr/bin/false").runtime }
    end
  end

  # The command really loads ASan into Ruby: the runtime is among the files
  # the process has mapped (lsof on macOS, /proc/self/maps on Linux), and
  # the variable that loaded it survives for child processes.
  def test_the_command_runs_tests_in_a_ruby_with_asan_loaded
    in_tree do |root|
      build = tree(root, "/usr/bin/c++")
      mapped = if PLATFORM == "linux"
        'File.read("/proc/self/maps")'
      else
        'IO.popen(["lsof", "-p", Process.pid.to_s, "-Fn"], &:read)'
      end
      variable = SanitizedBuild::PRELOADS.fetch(PLATFORM)
      probe = write(root, "probe_test.rb", <<~RUBY)
        class ProbeTest < Minitest::Test
          def test_asan_is_loaded
            assert_includes #{mapped}, #{File.realpath(build.runtime).dump}
            assert_includes ENV.fetch(#{variable.dump}), #{File.basename(build.runtime, '.*').dump}
            assert_equal [#{build.lib.dump}, #{File.join(root, 'extra').dump}], $LOAD_PATH.first(2)
          end
        end
      RUBY

      output, status = Open3.capture2e(*build.command([probe], load_path: [File.join(root, "extra")]))
      assert status.success?, output
      assert_includes output, "1 runs, 5 assertions, 0 failures, 0 errors"
    end
  end

  # A, which Minitest's own test tasks pass to Minitest, reaches the
  # sanitized run's Minitest too: with --verbose it names each test as the
  # test starts, so a run that hangs shows which test it hangs in.
  def test_the_command_passes_the_options_in_a_to_minitest
    in_tree do |root|
      build = tree(root, "/usr/bin/c++")
      probe = write(root, "probe_test.rb", <<~RUBY)
        class ProbeTest < Minitest::Test
          def test_named = pass
        end
      RUBY

      output, status = Open3.capture2e(*build.command([probe], env: { "A" => "--verbose --name test_named" }))
      assert status.success?, output
      assert_match(/^ProbeTest#test_named = \d/, output)
      assert_includes output, "1 runs, 1 assertions"
    end
  end

  # The run starts without the TEST that picked the files of the run that
  # starts it, so a test in it that invokes a test task runs that task's
  # files rather than the same ones again.
  def test_the_command_runs_its_tests_without_the_outer_runs_selection
    in_tree do |root|
      probe = write(root, "probe_test.rb", <<~RUBY)
        class ProbeTest < Minitest::Test
          def test_unselected = assert_nil ENV["TEST"]
        end
      RUBY

      environment, *command = tree(root, "/usr/bin/c++").command([probe])
      output, status = Open3.capture2e({ "TEST" => "test/tasks/sanitized_suite_test.rb" }.merge(environment), *command)
      assert status.success?, output
      assert_includes output, "1 runs, 1 assertions, 0 failures"
    end
  end
end
