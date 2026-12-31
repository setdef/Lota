# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "json"
require "open3"
require_relative "rake_tasks"

module WindowsChecks
  # Builds the precompiled gem into pkg/, as rake package:native does, from
  # the extension, the preloader, and the DLLs that the job built.
  class PackageBuild
    # [environment] What the tasks get their PATH from.
    # [tasks] What loads and runs them.
    def initialize(environment: ENV, commands: Open3, tasks: RakeTasks)
      @environment = environment
      @commands = commands
      @tasks = tasks
    end

    def run
      find_tools
      @tasks.load("engine", "sources", "package")
      @tasks.run("sources:fetch")
      @tasks.run("package:native")
    end

    # Puts the tools mise.toml pins, such as the REUSE tool bin/setup.ps1
    # installs, on the PATH, where a shell that did not run under mise x has
    # none. A computer without mise has the tools its own way.
    private def find_tools
      printed, status = @commands.capture2("mise", "env", "--json")
      return unless status.success?

      _, path = JSON.parse(printed).find { |name, _| name.casecmp?("PATH") }
      @environment["PATH"] = path if path
    rescue Errno::ENOENT
      nil
    end
  end

  # Installs the precompiled gems +gems+ into an empty GEM_HOME and runs lota
  # from them, as rake package:deliver does.
  class Delivery
    def initialize(*gems, tasks: RakeTasks)
      @gems = gems
      @tasks = tasks
    end

    def run
      @tasks.load("engine", "package")
      @tasks.run("package:deliver", *@gems)
    end
  end
end
