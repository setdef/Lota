# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/windows_checks/dll_search"
require "stringio"

# What the check makes of where Windows found Lota's DLLs. A stand-in
# answers for the two Rubies that load Lota, so these show what each answer
# means, and not what Windows gives.
class DLLSearchTest < Minitest::Test
  include TreeHelper

  Status = Struct.new(:success?)
  PASSED = Status.new(true)
  FAILED = Status.new(false)
  REFUSED = ["-e:1:in 'require': 127: The specified procedure could not be found.   - C:/lota/native.so (LoadError)\n", FAILED].freeze

  # What the two Rubies answer: +preloaded+, which gets the paths of Lota's
  # folder and the decoys', and +bare+.
  Commands = Struct.new(:libraries, :preloaded, :bare, :ran, :decoys) do
    def capture2e(environment, *command, **_options)
      (self.ran ||= []) << [environment, command]
      folder = environment.fetch("PATH").split(File::PATH_SEPARATOR).first
      self.decoys = Dir.children(folder).to_h { |name| [name, File.read(File.join(folder, name))] }
      return bare if command.last == WindowsChecks::DLLSearch::BARE

      output, status = preloaded.call(libraries, folder)
      [Array(output).map { |path| "lota-package-check: mapped #{path.tr('/', '\\')}\n" }.join, status]
    end
  end

  OURS = -> (libraries, _decoys) { [["C:/Windows/System32/KERNEL32.DLL", "#{libraries}/SDL3.dll", "#{libraries}/OpenAL32.dll"], PASSED] }

  def check(preloaded: OURS, bare: REFUSED, msys2: "/msys2")
    in_tree do |root|
      %w[SDL3.dll OpenAL32.dll].each { |name| write(root, "libraries/#{name}", "Lota's") }
      @commands = Commands.new("#{root}/libraries", preloaded, bare)
      WindowsChecks::DLLSearch.new(libraries: "#{root}/libraries", decoy: write(root, "version.dll", "decoy"), msys2:,
        commands: @commands, out: StringIO.new).run
    end
  end

  def failure(...) = assert_raises(WindowsChecks::Failure) { check(...) }.message

  def test_lotas_dlls_from_lotas_folder_with_decoys_that_answer_pass
    check

    assert_equal({ "SDL3.dll" => "decoy", "OpenAL32.dll" => "decoy" }, @commands.decoys)
    assert_equal 2, @commands.ran.size
  end

  def test_the_decoys_come_first_on_a_players_path_and_msys2s_dlls_last
    check
    path = @commands.ran.first.first.fetch("PATH")

    assert_includes path, File::PATH_SEPARATOR + WindowsChecks::PLAYERS_PATH + File::PATH_SEPARATOR
    assert_equal File.expand_path("/msys2/bin"), File.expand_path(path[/[^;:]*\z/])

    check(msys2: nil)
    refute_includes @commands.ran.first.first.fetch("PATH"), "msys2"
  end

  def test_a_dll_of_lotas_from_elsewhere_or_not_loaded_fails
    decoy = -> (libraries, decoys) { [["#{libraries}/SDL3.dll", "#{decoys}/OpenAL32.dll"], PASSED] }

    assert_match(%r{\Anot loaded from .*/libraries: OpenAL32.dll\z}, failure(preloaded: decoy))
  end

  def test_a_dll_from_the_decoys_or_msys2_beside_lotas_fails
    beside = -> (libraries, decoys) { [["#{libraries}/SDL3.dll", "#{libraries}/OpenAL32.dll", "#{decoys}/SDL3.dll"], PASSED] }
    msys2 = -> (libraries, _) { [["#{libraries}/SDL3.dll", "#{libraries}/OpenAL32.dll", "/MSYS2/bin/zlib1.dll"], PASSED] }

    assert_match(%r{\Aloaded from the PATH: .*/sdl3.dll\z}, failure(preloaded: beside))
    assert_match(%r{\Aloaded from the PATH: .*/msys2/bin/zlib1.dll\z}, failure(preloaded: msys2))
  end

  def test_lota_not_loading_fails
    assert_match(/\ALota didn't load/, failure(preloaded: -> (*) { [[], FAILED] }))
  end

  # A decoy that Windows never took, whether the extension loaded or not.
  def test_decoys_that_did_not_answer_fail_the_check
    absent = ["-e:1:in 'require': 126: The specified module could not be found. (LoadError)\n", FAILED]

    assert_match(/no decoy answered/, failure(bare: absent))
    assert_match(/no decoy answered/, failure(bare: ["", PASSED]))
  end
end
