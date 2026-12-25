# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/linux_packages/computer"

# Computer says what a Linux computer has of the packages, here one the test
# makes: a folder of programs, and what they answer.
class LinuxPackagesComputerTest < Minitest::Test
  include TreeHelper

  Status = Struct.new(:success?)

  LDCONFIG = "2 libs found in cache\n\tlibX11.so.6 (libc6,x86-64) => /lib/libX11.so.6\n" \
    "\tlibGL.so.1 (libc6) => /lib32/libGL.so.1\n"

  # A computer in +dir+ with +programs+, each of whose commands +run+
  # answers.
  def computer(dir, *programs, libc: "glibc 2.39", &run)
    programs.each { |name| write(dir, "bin/#{name}") }
    path = ["#{dir}/added", "#{dir}/bin"].join(File::PATH_SEPARATOR)
    LinuxPackages::Computer.new(added: "#{dir}/added", root: dir, env: { "PATH" => path }, run:, libc: -> { libc },
      executable: File.method(:file?))
  end

  def test_a_program_counts_unless_it_is_only_where_the_packages_are
    in_tree do |dir|
      write(dir, "added/openbox")

      assert computer(dir, "make").program?("make")
      refute computer(dir, "make").program?("openbox")
    end
  end

  def test_a_library_counts_when_the_loader_finds_one_for_this_processor
    in_tree do |dir|
      computer = computer(dir) { |*command| (command == %w[/sbin/ldconfig -p]) ? [LDCONFIG, Status.new(true)] : flunk }

      assert computer.library?("libX11.so.6")
      refute computer.library?("libGL.so.1")
    end
  end

  def test_glibcs_version_counts_as_numbers_not_text
    in_tree do |dir|
      computer = computer(dir, libc: "glibc 2.35")

      assert computer.glibc?("2.4")
      assert computer.glibc?("2.35")
      refute computer.glibc?("2.36")
    end
  end

  def test_a_file_is_looked_for_in_its_file_system
    in_tree do |dir|
      write(dir, "usr/share/X11/locale/C")

      assert computer(dir).file?("usr/share/X11/locale")
      refute computer(dir).file?("usr/share/X11/xkb")
    end
  end

  def test_where_there_is_a_dpkg_the_list_says_what_is_missing
    in_tree do |dir|
      computer = computer(dir, "dpkg-query") { |*command| ["#{command.join("\n")}\n", Status.new(true)] }

      assert_equal %w[xvfb openbox], computer.missing(%w[xvfb openbox])
    end
  end

  # pkg-config isn't told where the packages are, or it would find them.
  def test_where_there_is_no_dpkg_pkg_config_and_the_path_say
    in_tree do |dir|
      computer = computer(dir, "make", "patch", "wmctrl", "Xvfb", "pkg-config") do |environment, *command|
        assert_equal({ "PATH" => "#{dir}/bin", "PKG_CONFIG_PATH" => nil }, environment)
        ["", Status.new(command != %w[pkg-config --exists sndio])]
      end

      assert_equal %w[openbox sndio], computer.missing([])
    end
  end

  def test_with_no_pkg_config_every_module_is_missing
    in_tree do |dir|
      assert_equal ["pkg-config", *LinuxPackages::Computer::MODULES],
        computer(dir, "make", "patch", "wmctrl", "Xvfb", "openbox").missing([])
    end
  end

  def test_only_where_there_is_a_dpkg_does_an_apt_command_install_them
    in_tree do |dir|
      assert_equal "Install what has these, by this Linux's names: x11 openbox", computer(dir).advice(%w[x11 openbox])
      assert_equal "sudo apt-get install --assume-yes xvfb openbox", computer(dir, "dpkg-query").advice(%w[xvfb openbox])
    end
  end
end
