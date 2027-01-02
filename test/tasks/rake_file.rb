# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rake"
require_relative "../replaced_method"

# Runs the tasks of one of the repository's Rake files in this process, with
# the commands they would run recorded instead. A test class says which file
# with rake_file, and names the tasks that the file finds already defined, as
# the Rakefile has Bundler's before it loads release.rake.
module RakeFile
  include ReplacedMethod

  # What runs a Rake file's top level, whose sh a task's block calls.
  MAIN = TOPLEVEL_BINDING.receiver

  # The tasks of each file, in an application of its own. A file loads once
  # per process: loading it again would lose what Ruby counted of its lines.
  @applications = {}

  def self.application(path, defined)
    @applications[path] ||= Rake::Application.new.tap do |application|
      previous = Rake.application
      Rake.application = application
      defined.each { |name| application.define_task(Rake::Task, name) { raise "#{name} ran" } }
      load path
    ensure
      Rake.application = previous
    end
  end

  def self.included(test)
    super
    test.define_singleton_method(:rake_file) do |path, defined: []|
      define_method(:application) { RakeFile.application(File.expand_path("../../#{path}", __dir__), defined) }
    end
  end

  def setup
    super
    @previous_application = Rake.application
    Rake.application = application
    application.tasks.each(&:reenable)
    @commands = []
  end

  def teardown
    Rake.application = @previous_application
    super
  end

  # The commands that the tasks run since the test began would have run.
  attr_reader :commands

  # Runs the task +name+'s own actions, without its prerequisites, with
  # +arguments+, and returns what it printed on standard output and on
  # standard error. Fails the test if it aborts.
  def run_task(name, *arguments)
    out, err, aborted = perform(name, arguments)
    flunk "rake #{name} aborted:\n#{err}" if aborted
    [out, err]
  end

  # What the task +name+ aborts with.
  def abort_of(name, *arguments)
    _, err, aborted = perform(name, arguments)
    assert aborted, "rake #{name} did not abort"
    err
  end

  private def perform(name, arguments)
    task = application[name]
    aborted = false
    out, err = capture_io do
      recording_commands { task.execute(Rake::TaskArguments.new(task.arg_names, arguments)) }
    rescue SystemExit
      aborted = true
    end
    [out, err, aborted]
  end

  private def recording_commands(&)
    ran = @commands
    record = -> (*command, **) { ran << command }
    replacing(MAIN, :sh, record) { replacing(MAIN, :ruby, record, &) }
  end
end
