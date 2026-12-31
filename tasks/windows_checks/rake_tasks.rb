# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "check"

module WindowsChecks
  # Lota's Rake tasks, for a job that has no bundle, whose gems Ruby would
  # have to compile there: Rake and Ruby's own gems are all they need.
  module RakeTasks
    # Loads tasks/NAME.rake for each of +names+, as the Rakefile does from
    # the checkout's folder, which the tasks' paths are relative to.
    def self.load(*names)
      require "rake"
      TOPLEVEL_BINDING.receiver.extend(Rake::DSL)
      Dir.chdir(ROOT)
      names.each { |name| Kernel.load(File.join(ROOT, "tasks/#{name}.rake")) }
    end

    # Runs the task +name+ with +arguments+, but not what it depends on,
    # which the job has built.
    def self.run(name, *arguments) = Rake::Task[name].execute(Rake::TaskArguments.new([], arguments))
  end
end
