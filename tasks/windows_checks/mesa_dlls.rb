# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "../native_format"
require_relative "check"

module WindowsChecks
  # Copies Mesa's OpenGL beside a program, where Windows looks first for the
  # opengl32.dll SDL loads by name, ahead of System32's, whose OpenGL 1.1
  # LÖVE refuses.
  class MesaDLLs
    # Mesa's OpenGL, and the driver it loads by name.
    WANTED = %w[opengl32.dll libgallium_wgl.dll].freeze

    # [bin] The folder with Mesa's DLLs, and those they need.
    # [folder] Where they go: the folder of Ruby's program, or another's.
    def initialize(bin, folder = RbConfig::CONFIG.fetch("bindir"), out: $stdout)
      @bin = bin
      @folder = folder
      @out = out
      @format = NativeFormat::PE.new
    end

    # Copies WANTED and every DLL of the folder's that one it copies needs. A
    # DLL that is there already stays, as Ruby's own must.
    def run
      waiting = WANTED.dup
      while (dll = waiting.shift)
        next @out.puts("#{dll}: already in #{@folder}") if File.exist?(File.join(@folder, dll))

        copy(dll)
        waiting.concat(@format.imports(File.join(@bin, dll)).select { |name| File.exist?(File.join(@bin, name)) })
      end
    end

    private def copy(dll)
      source = File.join(@bin, dll)
      raise Failure, "#{source} is missing" unless File.exist?(source)

      FileUtils.cp(source, @folder)
      @out.puts "#{dll}: copied from #{@bin}"
    end
  end
end
