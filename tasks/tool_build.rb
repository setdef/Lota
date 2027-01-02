# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "etc"
require "rbconfig"

# A tool mise.toml pins whose builds don't run on every computer. Where one
# can't, its task says why and leaves the check to CI, which runs it where it
# can: the verdict is on the files, the same on every system.
class ToolBuild
  # +glibc+ has the oldest one that each of its Linux builds loads, by the
  # arch, +darwin+ is the oldest Darwin its macOS build runs on, and
  # +unbuilt+ names the computers it has no build for, by how their arch
  # starts.
  def initialize(name:, glibc:, unbuilt:, darwin: 0)
    @name = name
    @glibc = glibc
    @darwin = darwin
    @unbuilt = unbuilt
  end

  # Why the tool can't run on this computer, or nil where it can.
  # +release+ is the running kernel's, which the arch of a Ruby built on an
  # older macOS doesn't say.
  def missing(arch: RbConfig::CONFIG["arch"], glibc: ToolBuild.glibc, release: Etc.uname[:release])
    unbuilt(arch) || old_macos(arch, release) || old_glibc(arch, glibc)
  end

  # Runs the block where the tool runs, and elsewhere says that +task+ leaves
  # its check to CI.
  def check(task, missing: self.missing)
    missing ? puts("#{task}: #{missing}; CI checks it") : yield
  end

  # The version of this computer's glibc, or nil where its C library is
  # another. +etc+ stands in for Etc, so a test runs both on every system.
  def self.glibc(etc = Etc)
    etc.confstr(etc::CS_GNU_LIBC_VERSION).split.last if etc.const_defined?(:CS_GNU_LIBC_VERSION)
  end

  private def unbuilt(arch)
    computer = @unbuilt.find { |start, _| arch.start_with?(start) }&.last
    "#{@name} has no build for #{computer}" if computer
  end

  # From Darwin 25, which is macOS 26, a macOS release is numbered one past
  # its Darwin.
  private def old_macos(arch, release)
    return unless arch.include?("darwin") && release.to_i < @darwin

    "#{@name}'s macOS build needs macOS #{@darwin + 1}"
  end

  private def old_glibc(arch, glibc)
    needed = @glibc[arch] if glibc
    return unless needed && Gem::Version.new(glibc) < Gem::Version.new(needed)

    "#{@name}'s Linux build needs glibc #{needed}, and this computer has #{glibc}"
  end

  ALIBI = new(name: "Alibi", glibc: { "x86_64-linux" => "2.28", "aarch64-linux" => "2.39" }, darwin: 25, unbuilt: {
    "aarch64-mingw" => "Windows on ARM64",
    "x86_64-darwin" => "macOS on Intel",
  })
  CUTTER = new(name: "Cutter", glibc: { "x86_64-linux" => "2.28", "aarch64-linux" => "2.39" }, darwin: 25, unbuilt: {
    "aarch64-mingw" => "Windows on ARM64",
    "x86_64-darwin" => "macOS on Intel",
  })
  CONVEYANCE = new(name: "Conveyance", glibc: { "x86_64-linux" => "2.28" }, darwin: 25, unbuilt: {
    "aarch64-mingw" => "Windows on ARM64",
    "aarch64-linux" => "Linux on ARM64",
    "x86_64-darwin" => "macOS on Intel",
  })
  CROSSLINT = new(name: "CrossLint", glibc: { "x86_64-linux" => "2.28" }, darwin: 25, unbuilt: {
    "aarch64-mingw" => "Windows on ARM64",
    "aarch64-linux" => "Linux on ARM64",
    "x86_64-darwin" => "macOS on Intel",
  })
  SHELLCHECK = new(name: "ShellCheck", glibc: {}, unbuilt: { "aarch64-mingw" => "Windows on ARM64" })
end
