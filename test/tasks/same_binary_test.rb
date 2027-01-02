# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/same_binary"
require "stringio"

# SameBinary compares two Mach-O libraries with what every link writes anew
# taken out. A stand-in takes it out here, where a binary is a text and its
# debug map is its lines that begin with "debug".
class SameBinaryTest < Minitest::Test
  STRIP = lambda do |*command, exception:|
    next unless command.include?("strip")

    File.write(command.last, File.readlines(command.last).grep_v(/\Adebug/).join)
  end

  def test_two_binaries_that_differ_only_in_what_is_taken_out_are_the_same
    assert same?("code\ndebug /one/m.o\n", "code\ndebug /two/m.o\n")
  end

  def test_two_binaries_whose_code_differs_are_not_the_same
    refute same?("code\ndebug /one/m.o\n", "other code\ndebug /one/m.o\n")
  end

  def test_the_binaries_it_is_given_are_left_as_they_were
    Dir.mktmpdir do |dir|
      one, two = write(dir, "code\ndebug one\n", "code\ndebug two\n")
      SameBinary.same?(one, two, run: STRIP)

      assert_equal(["code\ndebug one\n", "code\ndebug two\n"], [one, two].map { |path| File.read(path) })
    end
  end

  private def same?(one, two)
    Dir.mktmpdir { |dir| SameBinary.same?(*write(dir, one, two), run: STRIP) }
  end

  private def write(dir, *contents)
    contents.each_with_index.map do |content, index|
      File.join(dir, index.to_s).tap { |path| File.write(path, content) }
    end
  end

  def test_the_program_says_whether_they_are_the_same_and_exits_by_it
    Dir.mktmpdir do |dir|
      one, alike, other = write(dir, "code\n", "code\ndebug two\n", "other code\n")
      out = StringIO.new

      assert_equal [0, 1], [alike, other].map { |two| SameBinary.main(one, two, out:, run: STRIP) }
      assert_equal "the same code and data\ncode or data differ\n", out.string
    end
  end
end
