# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/windows_checks/warnings_as_errors"
require_relative "../../../tasks/windows_checks/windows_tidy"
require "stringio"

# What the Windows checks ask the compiler and clang-tidy, and what they
# make of the answers. A stand-in answers for both programs.
class WindowsCompilerChecksTest < Minitest::Test
  include TreeHelper

  Status = Struct.new(:success?)

  COMMAND = 'C:\ucrt64\bin\g++.exe -Werror -Wall -o CMakeFiles\lota.dir\native\math.cpp.obj -c C:\lota\ext\lota\native\math.cpp'
  OTHER = { "file" => "C:/lota/ext/lota/native/other.cpp", "command" => "g++ -c other.cpp" }.freeze

  # A compiler that fails the probe that reads out of bounds with +refusal+,
  # or compiles it without one, and compiles the other unless +broken+.
  Compiler = Struct.new(:probe, :refusal, :broken, :ran) do
    def capture2e(command)
      (self.ran ||= []) << command
      answer = File.read(probe).include?("a[3]") ? refusal : broken
      [answer.to_s, Status.new(answer.nil?)]
    end
  end

  GCC = "probe.cpp:2:56: error: array subscript 3 is above array bounds of 'int [2]' [-Werror=array-bounds=]\n"
  CLANG = "probe.cpp:2:55: error: array index 3 is past the end of the array [-Werror,-Warray-bounds]\n"

  def werror(refusal: GCC, broken: nil, command: COMMAND, file: "C:/lota/ext/lota/native/math.cpp")
    in_tree do |root|
      database = write(root, "compile_commands.json", JSON.generate([OTHER, { "file" => file, "command" => command }]))
      @probe = File.join(root, "probe.cpp")
      @compiler = Compiler.new(@probe, refusal, broken)
      WindowsChecks::WarningsAsErrors.new(database, probe: @probe, commands: @compiler, out: @out = StringIO.new).run
    end
  end

  def refused(...) = assert_raises(WindowsChecks::Failure) { werror(...) }.message

  def test_a_compiler_that_refuses_the_read_alone_passes_gcc_or_clang
    werror(refusal: CLANG)
    werror

    assert_includes @out.string, GCC
    assert_equal ["C:\\ucrt64\\bin\\g++.exe -Werror -Wall -o #{@probe}.obj -c #{@probe}"] * 2, @compiler.ran
  end

  def test_a_compiler_that_takes_the_read_or_refuses_both_files_or_fails_otherwise_does_not
    assert_match(/\Aan array read out of bounds compiled/, refused(refusal: nil))
    assert_match(/\Athe probe without the read did not compile:\nno Rice/, refused(broken: "no Rice"))
    assert_match(/\Athe probe failed for another reason:\nout of memory/, refused(refusal: "out of memory"))
  end

  def test_a_command_that_lets_other_warnings_pass_fails
    assert_match(/compiles without -Werror/, refused(command: COMMAND.sub("-Werror", "-Werror=array-bounds")))
    assert_match(/turns an error off/, refused(command: "#{COMMAND} -Wno-error=unused"))
  end

  def test_a_database_without_the_file_fails
    assert_match(%r{\Ano compile command for native/math.cpp}, refused(file: "C:/lota/ext/lota/native/more.cpp"))
    assert_match(%r{\Ano compile command for native/math.cpp}, refused(command: "g++ -Werror -c more.cpp"))
  end

  Files = Struct.new(:own_sources, :ext)

  # What stands in for CppGates::Tidy: it keeps what it is made with, and the
  # commands that clang-tidy would read, and answers +result+.
  Tidy = Struct.new(:result, :given, :commands) do
    def new(**given)
      self.given = given
      self.commands = JSON.parse(File.read(given.fetch(:compile_commands))).map { |entry| entry.fetch("command") }
      self
    end

    def check = result
  end

  def tidy(checked: 1, problems: [], commands: ["g++ -c a.cpp"])
    in_tree do |root|
      entries = commands.map { |command| { "file" => "a.cpp", "command" => command } }
      @tidy = Tidy.new(CppGates::Result.new(checked:, problems:))
      WindowsChecks::WindowsTidy.new(write(root, "compile_commands.json", JSON.generate(entries)), tidy: @tidy,
        database: "#{root}/tidy/compile_commands.json", files: Files.new(%w[a_windows.cpp], "ext"), out: @out = StringIO.new).run
    end
  end

  def test_clang_tidy_reads_windows_sources_with_commands_that_clang_takes
    tidy(commands: ['"C:/My Tools/g++.exe" -fno-keep-inline-dllexport -c a.cpp', "g++ -fno-keep-inline-dllexport-x -c a.cpp"])
    target = WindowsChecks::WindowsTidy::TARGET

    assert_equal ["\"C:/My Tools/g++.exe\" #{target} -c a.cpp", "g++ #{target} -fno-keep-inline-dllexport-x -c a.cpp"], @tidy.commands
    assert_equal [%w[a_windows.cpp], "ext"], @tidy.given.values_at(:files, :headers)
    assert_match(/1 files .* no problems/, @out.string)
  end

  def test_a_problem_or_no_source_to_read_fails
    assert_match(/\Aclang-tidy failed:\nunused/, assert_raises(WindowsChecks::Failure) { tidy(problems: %w[unused]) }.message)
    assert_match(/found no source/, assert_raises(WindowsChecks::Failure) { tidy(checked: 0) }.message)
  end
end
