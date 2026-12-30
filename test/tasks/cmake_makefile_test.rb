# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../ext/lota/cmake_makefile"

# The Makefile extconf.rb writes, which RubyGems and rake-compiler run.
class CMakeMakefileTest < Minitest::Test
  def makefile(windows: false, cmake: "/tools/cmake", build: "/lota/build")
    Lota::CMakeMakefile.new(cmake:, build:, sitearchdir: "/site", dlext: "so", windows:).to_s
  end

  def test_it_builds_with_cmake_and_installs_the_bundle_in_place_of_the_one_there
    text = makefile

    assert_includes text, "CMAKE = /tools/cmake\nBUILD = /lota/build\nBUNDLE = native.so\nsitearchdir = /site\n"
    assert_includes text, "all:\n\t$(CMAKE) --build $(BUILD)\n\tcp $(BUILD)/lib/lota/$(BUNDLE) $(BUNDLE)\n"
    assert_includes text, "cp $(BUNDLE) $(DESTDIR)$(sitearchdir)$(target_prefix)/$(BUNDLE).new\n" \
      "\tmv -f $(DESTDIR)$(sitearchdir)$(target_prefix)/$(BUNDLE).new $(DESTDIR)$(sitearchdir)$(target_prefix)/$(BUNDLE)\n"
    assert_includes text, "clean:\n\trm -f $(BUNDLE)\n"
    refute_includes text, "preload"
  end

  def test_on_windows_it_builds_and_installs_the_preloader_and_its_libraries_too
    text = makefile(windows: true)

    assert_includes text, "\tcp $(BUILD)/lib/lota/preload.so preload.so\n\trm -rf libraries\n" \
      "\tcp -R $(BUILD)/lib/lota/libraries libraries\n"
    assert_includes text, "\tcp preload.so $(DESTDIR)$(sitearchdir)$(target_prefix)/preload.so\n" \
      "\tcp -R libraries $(DESTDIR)$(sitearchdir)$(target_prefix)/\n"
  end

  def test_it_escapes_each_path_for_the_shell_make_runs
    text = makefile(cmake: "/my tools/cmake", build: "/my game/build")

    assert_includes text, "CMAKE = /my\\ tools/cmake\nBUILD = /my\\ game/build\n"
  end
end
