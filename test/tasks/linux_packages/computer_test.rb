# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/linux_packages/computer"

# Computer says what a Linux computer has of the packages, here one the test
# makes: a folder with programs that answer as the real ones do.
class LinuxPackagesComputerTest < Minitest::Test
  include TreeHelper

  LDCONFIG = <<~SH
    printf '2 libs found in cache\\n\\tlibX11.so.6 (libc6,x86-64) => /lib/libX11.so.6\\n\\tlibGL.so.1 (libc6) => /lib32/libGL.so.1\\n'
  SH

  # Writes the programs +tools+, by name, into +dir+'s bin.
  def tools(dir, tools)
    tools.each { |name, body| File.chmod(0o755, write(dir, "bin/#{name}", "#!/bin/sh\n#{body}")) }
  end

  def computer(dir)
    LinuxPackages::Computer.new(added: "#{dir}/added", root: dir, env: { "PATH" => "#{dir}/added:#{dir}/bin" },
      ldconfig: "#{dir}/bin/ldconfig")
  end

  def test_a_program_counts_unless_it_is_only_where_the_packages_are
    in_tree do |dir|
      tools(dir, "make" => "")
      File.chmod(0o755, write(dir, "added/openbox"))

      assert computer(dir).program?("make")
      refute computer(dir).program?("openbox")
    end
  end

  def test_a_library_counts_when_the_loader_finds_one_for_this_processor
    in_tree do |dir|
      tools(dir, "ldconfig" => LDCONFIG)

      assert computer(dir).library?("libX11.so.6")
      refute computer(dir).library?("libGL.so.1")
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
      tools(dir, "dpkg-query" => "")

      assert_equal %w[xvfb openbox], computer(dir).missing(%W[printf xvfb\nopenbox\n])
    end
  end

  def test_where_there_is_no_dpkg_pkg_config_and_the_path_say
    in_tree do |dir|
      tools(dir, "make" => "", "Xvfb" => "", "pkg-config" => %([ "$2" != xss ] && [ -z "$PKG_CONFIG_PATH" ]\n))

      assert_equal %w[openbox xss], computer(dir).missing(%w[false])
    end
  end

  def test_only_where_there_is_a_dpkg_does_an_apt_command_install_them
    in_tree do |dir|
      assert_equal "Install what has these, by this Linux's names: x11 openbox", computer(dir).advice(%w[x11 openbox])

      tools(dir, "dpkg-query" => "")

      assert_equal "sudo apt-get install --assume-yes xvfb openbox", computer(dir).advice(%w[xvfb openbox])
    end
  end

  def test_with_no_pkg_config_every_module_is_missing
    in_tree do |dir|
      tools(dir, "make" => "", "Xvfb" => "", "openbox" => "")

      assert_equal ["pkg-config", *LinuxPackages::Computer::MODULES], computer(dir).missing(%w[false])
    end
  end
end
