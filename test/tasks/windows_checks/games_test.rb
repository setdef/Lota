# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../../test_helper"
require_relative "../../../tasks/windows_checks/opengl_window"
require_relative "../../../tasks/windows_checks/restarted_game"
require "stringio"

# What the Windows checks make of the games they run. A stand-in answers for
# the lota program.
class WindowsCheckGamesTest < Minitest::Test
  Status = Struct.new(:exitstatus) do
    def success? = exitstatus.zero?
  end

  # A lota that prints +output+, logs +lines+, and ends with +status+.
  Commands = Struct.new(:output, :status, :lines, :ran) do
    def capture2e(environment, *command)
      self.ran = [environment, command]
      File.write(environment.fetch("LOTA_RESTART_LOG"), lines.map { |line| "#{line}\n" }.join) if lines
      [output, Status.new(status)]
    end
  end

  def open_window(output, status)
    @commands = Commands.new(output, status)
    WindowsChecks::OpenGLWindow.new(commands: @commands, out: StringIO.new).run
  end

  def test_a_window_that_draws_with_opengl_passes_and_so_does_a_context_the_engine_refuses
    open_window("renderer: OpenGL / 4.6 / NVIDIA\n", 0)
    open_window("error: Detected OpenGL version: 1.1\n", 1)
    environment, command = @commands.ran

    assert_equal WindowsChecks::PLAYERS_PATH, environment.fetch("PATH")
    assert_equal %w[exe/lota test/games/opengl], command.last(2).map { |path| path.delete_prefix("#{WindowsChecks::ROOT}/") }
  end

  def test_a_window_with_no_opengl_context_fails
    [["renderer: Vulkan\n", 0], ["renderer: OpenGL\n", 3], ["error: no window\n", 1], ["Detected OpenGL version", 0]].each do |answer|
      assert_raises(WindowsChecks::Failure, answer.inspect) { open_window(*answer) }
    end
  end

  LOADS = [
    'load pid=7 arguments=["chain"] restart=nil verbose=true ruby_runs=none',
    'load pid=7 arguments=["chain"] restart="café\nline" verbose=true ruby_runs=none',
    'load pid=7 arguments=["chain"] restart=[1.0, {"name" => "ada"}] verbose=true ruby_runs=none',
  ].freeze

  def restart(lines, status: 3)
    @commands = Commands.new("", status, [*lines, "at_exit pid=7"])
    WindowsChecks::RestartedGame.new(commands: @commands, out: StringIO.new).run
  end

  def test_restarts_that_hand_each_value_over_in_one_process_pass
    restart(LOADS)

    assert_equal %w[chain string table], @commands.ran.last.last(3)
  end

  def test_a_run_that_is_missing_or_reads_another_value_fails
    assert_match(/\Athe runs read nil, "café/, assert_raises(WindowsChecks::Failure) { restart(LOADS.first(2)) }.message)
    assert_raises(WindowsChecks::Failure) { restart(LOADS.values_at(0, 2, 1)) }
  end

  def test_a_run_in_a_process_of_its_own_fails
    error = assert_raises(WindowsChecks::Failure) { restart([*LOADS.first(2), LOADS.last.sub("pid=7", "pid=8")]) }

    assert_equal "the runs had processes of their own: 7, 8", error.message
  end

  def test_a_game_that_ends_with_another_status_fails
    assert_match(/another status than 3/, assert_raises(WindowsChecks::Failure) { restart(LOADS, status: 0) }.message)
  end
end
