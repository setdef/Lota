# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "etc"
require "rbconfig"
require_relative "alibi_build"

# Whether this computer can run the CrossLint that mise.toml pins. Where it
# can't, rake lint:crosslint says why and leaves the check to CI, which runs
# it where it can: the verdict is on the files, the same on every system.
module CrossLintBuild
  # The oldest glibc that CrossLint's Linux build loads.
  GLIBC = Gem::Version.new("2.39")

  # The oldest Darwin CrossLint's macOS build runs on, which is macOS 26's.
  DARWIN = 25

  # Why CrossLint can't run on this computer, or nil where it can. +darwin+
  # is the running kernel's release, which the arch of a Ruby built on an
  # older macOS doesn't say.
  def self.missing(arch: RbConfig::CONFIG["arch"], glibc: AlibiBuild.glibc, darwin: Etc.uname[:release])
    case arch
    when /\Aaarch64-mingw/ then "CrossLint has no build for Windows on ARM64"
    when /\Aaarch64-linux/ then "CrossLint has no build for Linux on ARM64"
    when /\Ax86_64-darwin/ then "CrossLint has no build for macOS on Intel"
    when /darwin/ then ("CrossLint's macOS build needs macOS 26" if darwin.to_i < DARWIN)
    else old_glibc(glibc)
    end
  end

  private_class_method def self.old_glibc(glibc)
    return unless glibc && Gem::Version.new(glibc) < GLIBC

    "CrossLint's Linux build needs glibc #{GLIBC}, and this computer has #{glibc}"
  end
end
