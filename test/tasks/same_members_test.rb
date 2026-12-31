# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "archive_image"
require_relative "../../.github/phones/same_members"

# .github/phones/same_members.rb, which CI's phone scripts run on the
# archives of two builds' phone projects. The archives here are written by
# ArchiveImage, in ar(5)'s two forms.
class SameMembersTest < Minitest::Test
  include TreeHelper
  include ArchiveImage

  def compare(one, two)
    in_tree do |root|
      paths = [one, two].each_with_index.map { |bytes, index| write_archive(root, "#{index}.a", bytes) }
      same, report = SameMembers.compare(*paths)
      [same, report.sub("#{root}/", "").sub("#{root}/", "")]
    end
  end

  def test_archives_whose_headers_differ_only_in_date_owner_and_mode_are_the_same
    assert_equal [true, "the same 2 members"],
      compare(archive(["a.o", "one"], ["b.o", "four"], date: 1), archive(["a.o", "one"], ["b.o", "four"], date: 2))
  end

  # BSD's long names are first in the data, and GNU's are in the "//" table,
  # which is no member, while "/", GNU's symbol table, is one.
  def test_a_long_name_is_read_in_bsds_form_and_in_gnus
    long = "a_member_with_a_long_name.o"

    in_tree do |root|
      bsd = write_archive(root, "bsd.a", archive([long, "code"], ["b.o", "b"]))
      gnu = write_archive(root, "gnu.a", gnu_archive(["/", "symbols"], [long, "code"], ["b.o", "b"]))

      assert_equal [[long, "code"], ["b.o", "b"]], SameMembers.members(bsd)
      assert_equal [["/", "symbols"], [long, "code"], ["b.o/", "b"]], SameMembers.members(gnu)
    end
  end

  def test_every_member_that_differs_is_named_with_its_size
    assert_equal [false, "1 of 2 members differ: member 1: b.o (2 bytes) and b.o (3 bytes)"],
      compare(archive(["a.o", "a"], ["b.o", "bb"]), archive(["a.o", "a"], ["b.o", "bbb"]))
    assert_equal [false, "1 of 1 members differ: member 0: a.o (1 bytes) and c.o (1 bytes)"],
      compare(archive(["a.o", "a"]), archive(["c.o", "a"]))
  end

  def test_archives_with_other_numbers_of_members_differ
    assert_equal [false, "0.a holds 2 members, 1.a 1"],
      compare(archive(["a.o", "a"], ["b.o", "b"]), archive(["a.o", "a"]))
  end

  # The folder's name before and after Fledge gave it a leading period.
  def test_the_name_of_fledges_temporary_folder_is_forgiven_and_said
    %w[.fledge-build-%s fledge-build%s].each do |form|
      one, two = %w[20261231-41-ab12 20270101-977-zz9].map { |run| "in /tmp/#{format(form, run)}/ext" }

      assert_equal [true, "the same 2 members, but for the name of fledge build's temporary folder in m.o"],
        compare(archive(["m.o", one], ["n.o", "n"]), archive(["m.o", two], ["n.o", "n"])), form
    end
  end

  def test_a_member_that_differs_in_anything_but_that_name_is_not_forgiven
    one = "/tmp/.fledge-build-20261231-41-ab12/ext code"
    two = "/tmp/.fledge-build-20261231-42-cd34/ext edoc"

    refute compare(archive(["m.o", one]), archive(["m.o", two])).first
    refute compare(archive(["m.o", one]), archive(["x.o", one.sub("41-ab12", "43-ef")])).first
  end

  def test_a_file_that_is_no_archive_is_refused
    in_tree do |root|
      error = assert_raises(RuntimeError) { SameMembers.members(write(root, "text", "code")) }

      assert_equal "#{root}/text is not an archive", error.message
    end
  end
end
