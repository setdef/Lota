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
  # +glibc+ is the oldest one its Linux build loads, and +unbuilt+ names the
  # computers it has no build for, by how their arch starts.
  def initialize(name:, glibc:, unbuilt:)
    @name = name
    @glibc = Gem::Version.new(glibc)
    @unbuilt = unbuilt
  end

  # Why the tool can't run on this computer, or nil where it can.
  def missing(arch: RbConfig::CONFIG["arch"], glibc: ToolBuild.glibc)
    unbuilt(arch) || old_glibc(glibc)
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

  private

  def unbuilt(arch)
    computer = @unbuilt.find { |start, _| arch.start_with?(start) }&.last
    "#{@name} has no build for #{computer}" if computer
  end

  def old_glibc(glibc)
    return unless glibc && Gem::Version.new(glibc) < @glibc

    "#{@name}'s Linux build needs glibc #{@glibc}, and this computer has #{glibc}"
  end

  ALIBI = new(name: "Alibi", glibc: "2.38", unbuilt: { "aarch64-mingw" => "Windows on ARM64" })
end
