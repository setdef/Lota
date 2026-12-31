# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "json"
require "open3"
require_relative "check"

module WindowsChecks
  # Whether the build's compiler still fails Lota's code for a warning. It
  # compiles a file with an array read out of bounds by the command that
  # compiles a file of Lota's, which must fail as an error, and the same file
  # without the read, which must not. That shows it for one warning, so the
  # command must also turn every warning into an error, and none back.
  class WarningsAsErrors
    # The function that both files have, but for the element it reads.
    PROBE = <<~CPP
      #include "native/binding.hpp"
      int lota_probe(int i) { int a[2] = {i, i + 1}; return a[%d]; }
    CPP

    # The file of Lota's whose command compiles the probe.
    SOURCE = "native/math.cpp"

    # The same in a command, however it spells the path, but not the object
    # or dependency files named after it.
    SOURCE_ARGUMENT = %r{(?<=\s)\S*native[\\/]math\.cpp(?=\s|\z)}

    # How GCC and clang name the warning when it is an error.
    REFUSAL = /-Werror[=,]-?W?array-bounds/

    # [compile_commands] The build's compilation database, which CMake wrote.
    # [probe] Where to write the probe, in the checkout, whose folders the
    #   command's options may name relative to it.
    def initialize(compile_commands, probe: File.join(ROOT, "tmp/werror_probe.cpp"), commands: Open3, out: $stdout)
      @compile_commands = compile_commands
      @probe = probe
      @commands = commands
      @out = out
    end

    def run
      output, status = compile(1)
      raise Failure, "the probe without the read did not compile:\n#{output}" unless status.success?

      output, status = compile(3)
      raise Failure, "an array read out of bounds compiled:\n#{output}" if status.success?
      raise Failure, "the probe failed for another reason:\n#{output}" unless output.match?(REFUSAL)

      @out.puts "Lota's code still fails on a warning:", output.lines.grep(REFUSAL).first
    end

    # Compiles the probe that reads +element+. The command is one that CMake
    # wrote as a line for a shell, so a shell takes it.
    private def compile(element)
      File.binwrite(@probe, format(PROBE, element))
      @commands.capture2e(command)
    end

    private def command
      entry = JSON.parse(File.read(@compile_commands)).find { |item| item.fetch("file").end_with?(SOURCE) }
      command = entry&.fetch("command")
      raise Failure, "no compile command for #{SOURCE} in #{@compile_commands}" unless command&.match?(SOURCE_ARGUMENT)
      raise Failure, "the extension compiles without -Werror: #{command}" unless command.match?(/ -Werror(?= |\z)/)
      raise Failure, "the extension turns an error off: #{command}" if command.include?("-Wno-error")

      command.gsub(SOURCE_ARGUMENT, @probe).sub(/-o \S+/, "-o #{@probe}.obj")
    end
  end
end
