# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/linux_packages/links"

# Links points a checkout at unpacked packages, for what its computer lacks.
class LinuxPackagesLinksTest < Minitest::Test
  include TreeHelper

  # A computer that has the programs, libraries, and files it is given.
  Has = Struct.new(:programs, :libraries, :files) do
    def program?(name) = programs.include?(name)
    def library?(name) = libraries.include?(name)
    def file?(path) = files.include?(path)
  end

  BARE = Has.new([], [], []).freeze
  FURNISHED = Has.new(%w[make openbox], %w[libX11.so.6 libGLX_mesa.so.0], %w[usr/share/X11/locale]).freeze

  # Points a checkout on +computer+ at some packages, and yields its folder
  # and theirs.
  def linked(computer)
    in_tree do |dir|
      root = File.join(dir, "root")
      %w[make Xvfb openbox].each { |name| write(root, "usr/bin/#{name}") }
      write(root, "usr/lib/x86_64-linux-gnu/libX11.so.6")
      write(root, "lib/x86_64-linux-gnu/libz.so.1")
      write(root, "usr/lib/x86_64-linux-gnu/pulseaudio/libpulsecommon-15.99.so")
      File.symlink("libX11.so.6", File.join(root, "usr/lib/x86_64-linux-gnu/libX11.so"))
      folder = File.join(dir, "checkout/packages")
      links = LinuxPackages::Links.new(folder:, computer:)
      FileUtils.mkdir_p(File.dirname(folder))
      links.make(root)
      yield folder, root, links
    end
  end

  def test_a_bare_computer_gets_every_program_and_library
    linked(BARE) do |folder, root|
      assert_equal %w[Xvfb make openbox], Dir.children(File.join(folder, "bin")).sort
      assert_equal "#{root}/usr/bin/make", File.readlink(File.join(folder, "bin/make"))
      assert_equal %w[libX11.so.6 libpulsecommon-15.99.so libz.so.1], Dir.children(File.join(folder, "lib")).sort
    end
  end

  def test_a_computers_own_programs_and_libraries_stay_in_use
    linked(FURNISHED) do |folder, _root|
      assert_equal %w[Xvfb], Dir.children(File.join(folder, "bin"))
      assert_equal %w[libpulsecommon-15.99.so libz.so.1], Dir.children(File.join(folder, "lib")).sort
    end
  end

  # Xvfb runs usr/bin/xkbcomp, which is in the packages' folder.
  def test_xvfb_starts_in_the_packages_folder_with_its_keyboards_files
    linked(BARE) do |folder, root|
      write(root, "usr/bin/Xvfb", "#!/bin/sh\npwd\necho \"$@\"\n")
      File.chmod(0o755, File.join(root, "usr/bin/Xvfb"))

      assert_equal "#{root}\n-xkbdir #{root}/usr/share/X11/xkb :300 -screen 0\n",
        run!(folder, File.join(folder, "bin/Xvfb"), ":300", "-screen", "0")
    end
  end

  def test_the_variables_come_before_what_each_holds
    linked(BARE) do |folder, root|
      env = File.readlines(File.join(folder, "env"), chomp: true)

      assert_includes env, "LD_LIBRARY_PATH=#{folder}/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      assert_includes env, "C_INCLUDE_PATH=#{root}/usr/include:#{root}/usr/include/x86_64-linux-gnu" \
        "${C_INCLUDE_PATH:+:$C_INCLUDE_PATH}"
    end
  end

  def test_only_a_computer_without_mesa_or_x11s_locales_is_told_where_the_packages_are
    names = %w[LIBGL_DRIVERS_PATH XLOCALEDIR]

    linked(BARE) { |_folder, root, links| assert_equal names, names & links.environment(root).keys }
    linked(FURNISHED) { |_folder, root, links| assert_empty names & links.environment(root).keys }
  end

  def test_a_checkout_can_go_back_to_the_computers_packages
    linked(BARE) do |folder, _root, links|
      links.remove

      refute File.exist?(folder)
    end
  end
end
