# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/crosslint_build"

# CrossLintBuild says whether the CrossLint mise.toml pins runs on a computer.
class CrossLintBuildTest < Minitest::Test
  def missing(arch, glibc: nil, darwin: "25.0.0") = CrossLintBuild.missing(arch:, glibc:, darwin:)

  def test_it_runs_where_it_has_a_build
    assert_nil missing("arm64-darwin25")
    assert_nil missing("x86_64-linux", glibc: "2.39")
    assert_nil missing("x64-mingw-ucrt")
  end

  # The kernel's release says which macOS this is, not the one Ruby was built
  # for, and Darwin 25 is macOS 26.
  def test_an_older_macos_is_named_as_why_it_cannot_run
    assert_equal "CrossLint's macOS build needs macOS 26", missing("arm64-darwin23", darwin: "24.6.0")
  end

  # Ubuntu 22.04, where CI's Linux gates run, has glibc 2.35.
  def test_an_older_glibc_is_named_as_why_it_cannot_run
    assert_equal "CrossLint's Linux build needs glibc 2.39, and this computer has 2.35",
      missing("x86_64-linux", glibc: "2.35")
  end

  def test_the_processors_it_has_no_build_for_are_named
    assert_equal "CrossLint has no build for Windows on ARM64", missing("aarch64-mingw-ucrt")
    assert_equal "CrossLint has no build for Linux on ARM64", missing("aarch64-linux", glibc: "2.43")
    assert_equal "CrossLint has no build for macOS on Intel", missing("x86_64-darwin25")
  end
end
