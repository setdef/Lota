# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require "open3"
require "tmpdir"
require_relative "../native_format"
require_relative "check"

module WindowsChecks
  # Whether Lota loads its DLLs from its folder on a computer whose PATH,
  # where Windows looks for a DLL that an extension links, has others of the
  # same names. The PATH starts with a decoy of each, a DLL of Windows'
  # renamed, and ends with MSYS2's.
  #
  # Without Lota's preloader Windows takes a decoy, and the extension
  # doesn't load. The check asks for that too, since decoys that Windows
  # wouldn't take would prove nothing.
  class DLLSearch
    # Where Windows' PowerShell is, with which the report below lists the
    # DLLs.
    POWERSHELL = "#{SYSTEM}/WindowsPowerShell/v1.0".freeze

    # Loads Lota as a game does, with OpenAL Soft playing into a file, as
    # the tests have it, and lists the DLLs that the process has.
    PRELOADED = <<~RUBY + NativeFormat::PE.new.report_libraries
      require "./test/engine_helper"
      EngineHelper.open_modules(:Data, :Sound, :Audio)
    RUBY

    # Loads the extension alone.
    BARE = %(require "lota/native")

    # What Ruby says of Windows' ERROR_PROC_NOT_FOUND: it found a DLL of the
    # right name without a function that the extension imports from it.
    DECOY_ANSWERED = /\b127: .*\(LoadError\)/

    # [libraries] The folder of Lota's DLLs.
    # [decoy] The DLL that stands in for each.
    # [msys2] The folder of MSYS2's DLLs, or nil without one.
    def initialize(libraries: LIBRARIES, decoy: "#{SYSTEM}/version.dll", msys2: ENV.fetch("MINGW_PREFIX", nil),
      commands: Open3, out: $stdout
    )
      @libraries = libraries
      @decoy = decoy
      @msys2 = msys2
      @commands = commands
      @out = out
    end

    def run
      Dir.mktmpdir("lota-decoys-") do |folder|
        decoys = File.realpath(folder)
        names = Dir.children(@libraries).sort
        names.each { |name| FileUtils.cp(@decoy, File.join(decoys, name)) }
        elsewhere = [decoys, *(File.join(@msys2, "bin") if @msys2)]
        check_preloaded(names, elsewhere, ruby(PRELOADED, elsewhere))
        check_bare(ruby(BARE, elsewhere))
      end
    end

    # What a Ruby that runs +program+ prints, with the first of the folders
    # +elsewhere+ ahead of a player's PATH, and the others after it.
    private def ruby(program, elsewhere)
      path = [elsewhere.first, PLAYERS_PATH, POWERSHELL, *elsewhere.drop(1)].join(File::PATH_SEPARATOR)
      environment = { "PATH" => path, "ALSOFT_CONF" => File.join(ROOT, "test/alsoft.conf"), "LOTA_TEST_HOME" => elsewhere.first }
      @out.puts "PATH #{path}"
      output, status = @commands.capture2e(environment, RbConfig.ruby, "-Ilib", "-e", program, chdir: ROOT)
      @out.puts output
      [output, status]
    end

    private def check_preloaded(names, elsewhere, (output, status))
      raise Failure, "Lota didn't load (#{status})" unless status.success?

      loaded = NativeFormat::PE.new.loaded(output).map { |path| File.expand_path(path).downcase }
      missing = names.reject { |name| loaded.include?(File.expand_path(name, @libraries).downcase) }
      raise Failure, "not loaded from #{@libraries}: #{missing.join(', ')}" if missing.any?

      folders = elsewhere.map { |folder| File.join(File.expand_path(folder), "").downcase }
      strays = loaded.select { |path| path.start_with?(*folders) }
      raise Failure, "loaded from the PATH: #{strays.join(', ')}" if strays.any?
    end

    private def check_bare((output, status))
      return if output.match?(DECOY_ANSWERED)

      raise Failure, "without Lota's preloader, no decoy answered (#{status}), so the check above proves nothing"
    end
  end
end
