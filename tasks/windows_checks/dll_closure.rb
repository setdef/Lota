# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../native_format"
require_relative "check"

module WindowsChecks
  # Whether Windows, Ruby, or Lota has every DLL that the extension, the
  # preloader, and Lota's DLLs import. NativeFormat::PE asks the same of a
  # packaged gem, by a list of Windows' DLLs; this asks this computer's
  # Windows, right after the build.
  #
  # It also fails a binary that takes one of Windows' functions from Ruby's
  # DLL. That DLL exports Sleep, its rb_w32_Sleep, which needs a thread of
  # Ruby's, so a binary that binds Windows' Sleep to it crashes when a
  # thread Ruby doesn't know sleeps, as winpthreads' threads do as they
  # start.
  class DLLClosure
    # The start of the names of the UCRT's API sets, which are no files.
    API_SETS = NativeFormat::PE::API_SETS

    # [lota] The folder of the extension and the preloader, with Lota's DLLs
    #   in a folder of its own.
    # [ruby] The name of Ruby's DLL, and +ruby_folder+ the folder it is in.
    # [system] The folder of Windows' DLLs.
    # [kernel32] The library whose functions no binary may take from Ruby's.
    def initialize(lota: File.dirname(LIBRARIES), ruby: RbConfig::CONFIG.fetch("LIBRUBY_SO"),
      ruby_folder: RbConfig::CONFIG.fetch("bindir"), system: "C:/Windows/System32", kernel32: "kernel32.dll", out: $stdout
    )
      @lota = lota
      @libraries = File.join(lota, "libraries")
      @ruby = ruby
      @folders = { "Lota's" => @libraries, "Ruby's" => ruby_folder, "Windows'" => system }
      @kernel32 = kernel32
      @out = out
      @format = NativeFormat::PE.new
    end

    def run
      binaries = %w[native.so preload.so].map { |name| File.join(@lota, name) } + Dir[File.join(@libraries, "*.dll")]
      problems = binaries.flat_map { |binary| strangers(binary) + borrowed(binary) }
      raise Failure, problems.join("\n") if problems.any?
    end

    # Each DLL that +binary+ imports and nobody has.
    private def strangers(binary)
      name = File.basename(binary)
      @out.puts "#{name}: #{File.size(binary)} bytes"
      @format.imports(binary).filter_map do |dll|
        owner = owner(dll)
        @out.puts "  #{dll} (#{owner || 'nobody\'s'})"
        "#{dll}, which #{name} imports, is neither Windows', Ruby's, nor Lota's" unless owner
      end
    end

    private def owner(dll)
      return "Windows'" if dll.start_with?(API_SETS)

      @folders.find { |_, folder| File.exist?(File.join(folder, dll)) }&.first
    end

    # Each function of Windows' that +binary+ takes from Ruby's DLL.
    private def borrowed(binary)
      names = @format.functions(binary, @ruby)
      @out.puts "  #{names.size} functions from #{@ruby}"
      names.select { |function| windows.sym_defined?(function) }
        .map { |function| "#{File.basename(binary)} imports #{function}, a function of Windows', from #{@ruby}" }
    end

    private def windows
      require "fiddle"
      @windows ||= Fiddle::Handle.new(@kernel32)
    end
  end
end
