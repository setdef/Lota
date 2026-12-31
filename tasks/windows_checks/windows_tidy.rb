# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "../cpp_gates"
require_relative "check"

module WindowsChecks
  # Whether clang-tidy finds nothing in the C++ that only Windows compiles,
  # as rake cpp:tidy:platform asks on macOS and Linux.
  class WindowsTidy
    # What clang-tidy compiles for: the MinGW target the build's GCC
    # compiles for, rather than the Microsoft one LLVM's own Windows build
    # assumes, whose headers and library the build does not use.
    TARGET = "--target=x86_64-w64-windows-gnu"

    # An option of GCC's that the build's commands have, and that clang, which
    # clang-tidy compiles with, refuses.
    GCC_ONLY = / -fno-keep-inline-dllexport(?= |\z)/

    # The compiler that starts a command, in quotes where its path has a
    # space.
    COMPILER = /\A(?:"[^"]*"|\S+)/

    # [compile_commands] The build's compilation database, which CMake wrote.
    # [database] Where to write the one that clang-tidy reads.
    # [files] What Lota's C++ is, as CppGates::Files answers it.
    # [tidy] What checks it, made as CppGates::Tidy is.
    def initialize(compile_commands, database: File.join(ROOT, "tmp/tidy/compile_commands.json"),
      files: CppGates::Files.new(root: ROOT, platform: "windows"), tidy: CppGates::Tidy, out: $stdout
    )
      @compile_commands = compile_commands
      @database = database
      @files = files
      @tidy = tidy
      @out = out
    end

    def run
      write_database
      result = @tidy.new(files: @files.own_sources, config: File.join(ROOT, "ext/.clang-tidy"),
        compile_commands: @database, headers: @files.ext).check
      raise Failure, "clang-tidy failed:\n#{result.problems.join("\n")}" unless result.ok?
      raise Failure, "clang-tidy found no source that only Windows compiles" if result.checked.zero?

      @out.puts "clang-tidy: #{result.checked} files that only Windows compiles, no problems"
    end

    private def write_database
      entries = JSON.parse(File.read(@compile_commands)).map do |entry|
        command = entry.fetch("command").gsub(GCC_ONLY, "").sub(COMPILER) { |compiler| "#{compiler} #{TARGET}" }
        entry.merge("command" => command)
      end
      FileUtils.mkdir_p(File.dirname(@database))
      File.write(@database, JSON.pretty_generate(entries))
    end
  end
end
