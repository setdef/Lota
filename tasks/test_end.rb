# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Whether a test process got to the end of its tests. Its exit status alone
# doesn't say: Process.kill(:KILL, Process.pid) ends a Ruby on Windows with
# status 0, as exit!(0) does on every system.
class TestEnd
  # The variable that names the file the process writes once Minitest has
  # run.
  MARK = "LOTA_TEST_END"

  # What the test process runs before it loads a test file. It takes MARK out
  # of the environment, so that no process a test starts writes the file.
  PROGRAM = %(require "minitest"; (mark = ENV.delete("#{MARK}")) && Minitest.after_run { File.write(mark, "") })

  # [path] The file the process writes.
  def initialize(path) = @path = path

  # What the process gets in its environment.
  def environment = { MARK => @path }

  # Whether the process wrote the file.
  def reached? = File.exist?(@path)
end
