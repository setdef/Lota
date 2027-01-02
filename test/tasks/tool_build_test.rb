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

  def alibi(arch, glibc: nil, release: "25.0.0") = ToolBuild::ALIBI.missing(arch:, glibc:, release:)

  def crosslint(arch, glibc: nil, release: "25.0.0") = ToolBuild::CROSSLINT.missing(arch:, glibc:, release:)

  def cutter(arch, glibc: nil, release: "25.0.0") = ToolBuild::CUTTER.missing(arch:, glibc:, release:)

  # Ubuntu 22.04, where CI's Linux gates run, has glibc 2.35.
  def test_alibi_runs_on_macos_and_on_linux_with_a_new_enough_glibc
    assert_nil alibi("arm64-darwin25")
    assert_nil alibi("x86_64-linux", glibc: "2.35")
    assert_nil alibi("aarch64-linux", glibc: "2.39")
    assert_nil alibi("x64-mingw-ucrt")
  end

  def test_an_older_glibc_is_named_as_why_a_tool_cannot_run
    assert_equal "Alibi's Linux build needs glibc 2.28, and this computer has 2.27",
      alibi("x86_64-linux", glibc: "2.27")
    assert_equal "Alibi's Linux build needs glibc 2.39, and this computer has 2.35",
      alibi("aarch64-linux", glibc: "2.35")
  end

  def test_the_computers_alibi_has_no_build_for_are_named
    assert_equal "Alibi has no build for Windows on ARM64", alibi("aarch64-mingw-ucrt")
    assert_equal "Alibi has no build for macOS on Intel", alibi("x86_64-darwin25")
  end

  def test_crosslint_runs_where_it_has_a_build
    assert_nil crosslint("arm64-darwin25")
    assert_nil crosslint("x86_64-linux", glibc: "2.28")
    assert_nil crosslint("x64-mingw-ucrt")
  end

  # The kernel's release says which macOS this is, not the one Ruby was built
  # for, and Darwin 25 is macOS 26.
  def test_an_older_macos_is_named_as_why_a_tool_cannot_run
    assert_equal "CrossLint's macOS build needs macOS 26", crosslint("arm64-darwin23", release: "24.6.0")
    assert_equal "Alibi's macOS build needs macOS 26", alibi("arm64-darwin23", release: "24.6.0")
  end

  def test_an_older_glibc_is_named_as_why_crosslint_cannot_run
    assert_equal "CrossLint's Linux build needs glibc 2.28, and this computer has 2.27",
      crosslint("x86_64-linux", glibc: "2.27")
  end

  def test_the_computers_crosslint_has_no_build_for_are_named
    assert_equal "CrossLint has no build for Windows on ARM64", crosslint("aarch64-mingw-ucrt")
    assert_equal "CrossLint has no build for Linux on ARM64", crosslint("aarch64-linux", glibc: "2.43")
    assert_equal "CrossLint has no build for macOS on Intel", crosslint("x86_64-darwin25")
  end

  def test_conveyance_runs_where_it_has_a_build_and_says_why_elsewhere
    conveyance = -> (arch, glibc: nil, release: "25.0.0") { ToolBuild::CONVEYANCE.missing(arch:, glibc:, release:) }

    assert_nil conveyance.call("arm64-darwin25")
    assert_nil conveyance.call("x86_64-linux", glibc: "2.28")
    assert_nil conveyance.call("x64-mingw-ucrt")
    assert_equal "Conveyance's macOS build needs macOS 26", conveyance.call("arm64-darwin24", release: "24.6.0")
    assert_equal "Conveyance's Linux build needs glibc 2.28, and this computer has 2.27", conveyance.call("x86_64-linux", glibc: "2.27")
    assert_equal "Conveyance has no build for Windows on ARM64", conveyance.call("aarch64-mingw-ucrt")
    assert_equal "Conveyance has no build for Linux on ARM64", conveyance.call("aarch64-linux", glibc: "2.43")
    assert_equal "Conveyance has no build for macOS on Intel", conveyance.call("x86_64-darwin25")
  end

  # Ubuntu 22.04, where CI's Linux gates run, has glibc 2.35.
  def test_cutters_build_for_linux_on_arm64_needs_a_newer_glibc_than_its_other
    assert_nil cutter("x86_64-linux", glibc: "2.35")
    assert_nil cutter("aarch64-linux", glibc: "2.39")
    assert_equal "Cutter's Linux build needs glibc 2.39, and this computer has 2.35", cutter("aarch64-linux", glibc: "2.35")
  end

  def test_the_computers_cutter_has_no_build_for_are_named
    assert_equal "Cutter has no build for Windows on ARM64", cutter("aarch64-mingw-ucrt")
    assert_equal "Cutter has no build for macOS on Intel", cutter("x86_64-darwin25")
    assert_equal "Cutter's macOS build needs macOS 26", cutter("arm64-darwin23", release: "24.6.0")
    assert_nil cutter("x64-mingw-ucrt")
  end

  def test_shellcheck_runs_everywhere_but_on_windows_on_arm64
    %w[x86_64-linux aarch64-linux arm64-darwin25 x64-mingw-ucrt].each do |arch|
      assert_nil ToolBuild::SHELLCHECK.missing(arch:, glibc: "2.28", release: "20.0.0"), arch
    end
    assert_equal "ShellCheck has no build for Windows on ARM64",
      ToolBuild::SHELLCHECK.missing(arch: "aarch64-mingw-ucrt", glibc: nil, release: "10")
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
