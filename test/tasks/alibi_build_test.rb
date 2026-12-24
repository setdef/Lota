# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/alibi_build"

# AlibiBuild says whether the Alibi mise.toml pins runs on a computer.
class AlibiBuildTest < Minitest::Test
  def test_it_runs_on_macos_and_on_linux_with_a_new_enough_glibc
    assert_nil AlibiBuild.missing(arch: "arm64-darwin25", glibc: nil)
    assert_nil AlibiBuild.missing(arch: "x86_64-linux", glibc: "2.38")
    assert_nil AlibiBuild.missing(arch: "aarch64-linux", glibc: "2.43")
    assert_nil AlibiBuild.missing(arch: "x64-mingw-ucrt", glibc: nil)
  end

  # Ubuntu 22.04, where CI's Linux gates run, has glibc 2.35.
  def test_an_older_glibc_is_named_as_why_it_cannot_run
    assert_equal "Alibi's Linux build needs glibc 2.38, and this computer has 2.35",
      AlibiBuild.missing(arch: "x86_64-linux", glibc: "2.35")
  end

  def test_windows_on_arm64_has_no_build
    assert_equal "Alibi has no build for Windows on ARM64", AlibiBuild.missing(arch: "aarch64-mingw-ucrt", glibc: nil)
  end
end
