# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../../test_helper"
require_relative "../../../tasks/windows_checks/packages"

# Which of Lota's Rake tasks the Windows checks build and deliver the gem
# with, and the PATH they get. Stand-ins answer for mise and for Rake.
class WindowsPackagesTest < Minitest::Test
  Status = Struct.new(:success?)

  # What stands in for RakeTasks, and keeps the PATH as each task ran.
  Tasks = Struct.new(:environment, :calls) do
    def load(*names) = calls << [:load, *names]
    def run(*task) = calls << [*task, environment["PATH"]]
  end

  # What stands in for Open3, whose mise prints +printed+, or is missing.
  Mise = Struct.new(:printed, :passed) do
    def capture2(*command)
      raise Errno::ENOENT, command.first unless printed

      [printed, Status.new(passed)]
    end
  end

  def build(printed, passed: true)
    environment = { "PATH" => "given" }
    tasks = Tasks.new(environment, [])
    WindowsChecks::PackageBuild.new(environment:, commands: Mise.new(printed, passed), tasks:).run
    tasks.calls
  end

  # mise on Windows calls it Path.
  def test_the_gem_is_built_from_fetched_archives_with_mises_tools_on_the_path
    assert_equal [[:load, "engine", "sources", "package"], ["sources:fetch", "mise's"], ["package:native", "mise's"]],
      build('{"MISE":"1","Path":"mise\'s"}')
  end

  def test_the_path_stays_where_mise_is_missing_fails_or_has_none
    [build(nil), build("no config", passed: false), build('{"MISE":"1"}')].each do |calls|
      assert_equal ["package:native", "given"], calls.last
    end
  end

  def test_the_gems_given_are_delivered
    tasks = Tasks.new({}, [])
    WindowsChecks::Delivery.new("a.gem", "b.gem", tasks:).run

    assert_equal [[:load, "engine", "package"], ["package:deliver", "a.gem", "b.gem", nil]], tasks.calls
  end
end
