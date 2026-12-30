# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../ext/lota/cmake_command"

# The command extconf.rb configures the extension's CMake tree with.
class CMakeCommandTest < Minitest::Test
  # A command for a tree whose cache has +cache+, with +env+ and +ninja+.
  def command(cache: "", env: {}, ninja: "/tools/ninja", definitions: {})
    Lota::CMakeCommand.new(cmake: "/tools/cmake", source: "/lota/ext", build: "/lota/build", ninja:, cache:, env:)
      .to_a(definitions)
  end

  def test_it_configures_the_source_into_the_build_tree_with_each_definition_last
    words = command(definitions: { "LOTA_SANITIZE:BOOL" => "ON" })

    assert_equal ["/tools/cmake", "-S", "/lota/ext", "-B", "/lota/build"], words.first(5)
    assert_equal "-DLOTA_SANITIZE:BOOL=ON", words.last
  end

  # A tree keeps the path of the ninja that configured it.
  def test_it_names_the_ninja_there_is_now
    assert_equal ["-G", "Ninja", "-DCMAKE_MAKE_PROGRAM:FILEPATH=/tools/ninja"], command[5, 3]
  end

  def test_it_leaves_the_generator_to_cmake_where_there_is_no_ninja
    assert_empty command(ninja: nil).grep(/Ninja|CMAKE_MAKE_PROGRAM/)
  end

  def test_it_names_each_compiler_launcher_the_environment_names
    words = command(env: { "CMAKE_CXX_COMPILER_LAUNCHER" => "/tools/ccache", "CMAKE_OBJC_COMPILER_LAUNCHER" => "/tools/ccache" })

    assert_includes words, "-DCMAKE_CXX_COMPILER_LAUNCHER:STRING=/tools/ccache"
    assert_includes words, "-DCMAKE_OBJC_COMPILER_LAUNCHER:STRING=/tools/ccache"
  end

  # A tree keeps a launcher that the environment no longer names.
  def test_it_clears_the_launchers_of_c_and_cxx_that_the_environment_does_not_name
    assert_equal %w[-DCMAKE_C_COMPILER_LAUNCHER:STRING= -DCMAKE_CXX_COMPILER_LAUNCHER:STRING=],
      command.grep(/LAUNCHER/)
  end

  def test_it_clears_a_launcher_of_objective_cs_that_the_tree_has
    words = command(cache: "CMAKE_OBJCXX_COMPILER_LAUNCHER:STRING=/gone/ccache\n")

    assert_includes words, "-DCMAKE_OBJCXX_COMPILER_LAUNCHER:STRING="
    refute_includes words, "-DCMAKE_OBJC_COMPILER_LAUNCHER:STRING="
  end
end
