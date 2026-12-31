# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The checks of Lota on Windows (.github/windows_checks.rb), a class each.
# Each is made from the command's arguments, and its run says what it found,
# or raises Failure.
module WindowsChecks
  # Raised when a check fails; the message says what is wrong.
  class Failure < StandardError; end

  ROOT = File.expand_path("../..", __dir__)

  # Where the build puts the DLLs that Lota ships.
  LIBRARIES = File.join(ROOT, "lib/lota/libraries")
end
