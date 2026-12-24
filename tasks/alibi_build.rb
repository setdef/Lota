# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "etc"
require "rbconfig"

# Whether this computer can run the Alibi that mise.toml pins. Where it
# can't, rake lint:alibi says why and leaves the check to CI, which runs it
# where it can: the verdict is on the files, the same on every system.
module AlibiBuild
  # The oldest glibc that Alibi's Linux build loads.
  GLIBC = Gem::Version.new("2.38")

  # Why Alibi can't run on this computer, or nil where it can.
  def self.missing(arch: RbConfig::CONFIG["arch"], glibc: self.glibc)
    return "Alibi has no build for Windows on ARM64" if arch.start_with?("aarch64-mingw")
    return unless glibc && Gem::Version.new(glibc) < GLIBC

    "Alibi's Linux build needs glibc #{GLIBC}, and this computer has #{glibc}"
  end

  # The version of this computer's glibc, or nil where its C library is
  # another.
  def self.glibc
    Etc.confstr(Etc::CS_GNU_LIBC_VERSION).split.last if Etc.const_defined?(:CS_GNU_LIBC_VERSION)
  end
end
