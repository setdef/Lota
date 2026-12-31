# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig"

# The checks of Lota on Windows (.github/windows_checks.rb), a class each.
# Each is made from the command's arguments, and its run says what it found,
# or raises Failure.
module WindowsChecks
  # Raised when a check fails; the message says what is wrong.
  class Failure < StandardError; end

  ROOT = File.expand_path("../..", __dir__)

  # Where the build puts the DLLs that Lota ships.
  LIBRARIES = File.join(ROOT, "lib/lota/libraries")

  # The folder of Windows' DLLs.
  SYSTEM = "C:/Windows/System32"

  # The PATH of a player's computer, which has neither MSYS2 nor a compiler:
  # Ruby and Windows.
  PLAYERS_PATH = [RbConfig::CONFIG.fetch("bindir"), SYSTEM, "C:/Windows"].join(File::PATH_SEPARATOR).freeze
end
