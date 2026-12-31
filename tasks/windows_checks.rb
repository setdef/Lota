# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "windows_checks/compiled_notices"
require_relative "windows_checks/dll_closure"
require_relative "windows_checks/dll_search"
require_relative "windows_checks/mesa_dlls"
require_relative "windows_checks/opengl_window"
require_relative "windows_checks/packages"
require_relative "windows_checks/restarted_game"
require_relative "windows_checks/test_suite"
require_relative "windows_checks/warnings_as_errors"
require_relative "windows_checks/windows_tidy"

# The checks as commands. A job runs them on a Ruby with no gems but its own,
# so what a check needs beyond those, it loads as it runs.
module WindowsChecks
  # Each command's check, made from the command's arguments.
  CHECKS = {
    "notices" => CompiledNotices,
    "werror" => WarningsAsErrors,
    "tidy" => WindowsTidy,
    "closure" => DLLClosure,
    "load" => DLLSearch,
    "opengl" => OpenGLWindow,
    "restart" => RestartedGame,
    "package" => PackageBuild,
    "deliver" => Delivery,
    "mesa" => MesaDLLs,
    "tests" => TestSuite,
  }.freeze

  # Runs the check that the command line +arguments+ name, says on +err+ why
  # one fails, and answers the program's exit status.
  def self.run(arguments, err: $stderr)
    name, *rest = arguments
    check = CHECKS[name]
    unless check
      err.puts "usage: windows_checks.rb #{CHECKS.keys.join('|')} [ARGUMENT...]"
      return 2
    end

    check.new(*rest).run
    0
  rescue Failure => e
    err.puts e.message
    1
  end
end
