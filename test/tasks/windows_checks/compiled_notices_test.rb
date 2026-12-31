# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/windows_checks/compiled_notices"
require "stringio"

# What the Windows build says of the files of a library that it compiled. A
# stand-in answers for ninja.
class CompiledNoticesTest < Minitest::Test
  include TreeHelper

  Status = Struct.new(:success?)
  Commands = Struct.new(:answer, :status) do
    def capture2(*) = [answer, Status.new(status)]
  end

  # Runs the check on the sources +files+, of which ninja lists what the
  # block answers for the tree's root, and answers what it said.
  def notices(files = {}, passed: true)
    in_tree do |root|
      files.each { |path, text| write(root, "src/al/#{path}", text) }
      listed = "a.obj: #deps 2, deps mtime 1 (VALID)\n#{yield(root).map { |path| "    #{path}\n" }.join}\n"
      out = StringIO.new
      WindowsChecks::CompiledNotices.new("#{root}/build", "#{root}/src/al", commands: Commands.new(listed, passed), out:).run
      out.string.lines.drop(1).join
    end
  end

  MIT = "/* Copyright 2024 Ada. */\n// MIT\n"

  def test_it_lists_the_librarys_compiled_files_by_what_they_state
    files = {
      "a.cpp" => MIT,
      "b.h" => MIT,
      "c.h" => "# (C) COPYRIGHT 1999 Bob\n * copyright 1998 Al\nGNU Library General Public\n",
      "none.h" => "int a;\n",
      "uncompiled.h" => MIT,
    }

    said = notices(files) do |root|
      ["#{root}/src/al/b.h", "../src/al/a.cpp", "#{root}/src/al/b.h", "#{root}/src/al/c.h", "#{root}/src/al/none.h", "/usr/stdio.h"]
    end

    assert_equal <<~TEXT, said
      --- GNU Library General Public: (C) COPYRIGHT 1999 Bob | copyright 1998 Al
          c.h
      --- MIT: Copyright 2024 Ada.
          a.cpp
          b.h
      --- states nothing
          none.h
    TEXT
  end

  def test_a_build_that_ninja_cannot_read_or_that_compiled_none_of_the_library_fails
    unread = assert_raises(WindowsChecks::Failure) { notices(passed: false) { [] } }
    none = assert_raises(WindowsChecks::Failure) { notices { |root| ["#{root}/src/other/a.h"] } }

    assert_match(/\Aninja -t deps failed/, unread.message)
    assert_match(/compiled no file of/, none.message)
  end
end
