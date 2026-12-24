# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/tool_build"

# ToolBuild says whether a tool mise.toml pins runs on a computer.
class ToolBuildTest < Minitest::Test
  # Etc as it is where the C library is glibc.
  module WithGlibc
    CS_GNU_LIBC_VERSION = 2

    def self.confstr(_name) = "glibc 2.35"
  end

  def alibi(arch, glibc: nil) = ToolBuild::ALIBI.missing(arch:, glibc:)

  def test_alibi_runs_on_macos_and_on_linux_with_a_new_enough_glibc
    assert_nil alibi("arm64-darwin25")
    assert_nil alibi("x86_64-linux", glibc: "2.38")
    assert_nil alibi("aarch64-linux", glibc: "2.43")
    assert_nil alibi("x64-mingw-ucrt")
  end

  # Ubuntu 22.04, where CI's Linux gates run, has glibc 2.35.
  def test_an_older_glibc_is_named_as_why_a_tool_cannot_run
    assert_equal "Alibi's Linux build needs glibc 2.38, and this computer has 2.35",
      alibi("x86_64-linux", glibc: "2.35")
  end

  def test_alibi_has_no_build_for_windows_on_arm64
    assert_equal "Alibi has no build for Windows on ARM64", alibi("aarch64-mingw-ucrt")
  end

  def test_glibcs_version_is_read_where_there_is_a_glibc
    assert_equal "2.35", ToolBuild.glibc(WithGlibc)
    assert_nil ToolBuild.glibc(Module.new)
  end

  def test_a_tool_that_runs_here_has_its_check_run
    ran = false
    out, = capture_io { ToolBuild::ALIBI.check("lint:alibi", missing: nil) { ran = true } }

    assert ran
    assert_empty out
  end

  def test_a_tool_that_cannot_run_here_leaves_its_check_to_ci_and_says_why
    out, = capture_io do
      ToolBuild::ALIBI.check("lint:alibi", missing: "Alibi has no build here") { flunk "ran" }
    end

    assert_equal "lint:alibi: Alibi has no build here; CI checks it\n", out
  end
end
