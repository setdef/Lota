# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../pe_image"
require_relative "../../../tasks/windows_checks/mesa_dlls"
require "stringio"

# Which DLLs go beside a program for it to draw with Mesa.
class MesaDLLsTest < Minitest::Test
  include TreeHelper
  include PEImage

  # Runs the check on a folder of Mesa's with +dlls+ and a program's folder
  # with +present+, and answers what is in the latter, by name.
  def gather(dlls, present: {})
    in_tree do |root|
      FileUtils.mkdir_p(File.join(root, "ruby"))
      { "mesa" => dlls, "ruby" => present }.each do |folder, files|
        files.each { |name, bytes| File.binwrite(write(root, "#{folder}/#{name}"), bytes) }
      end
      WindowsChecks::MesaDLLs.new("#{root}/mesa", "#{root}/ruby", out: @out = StringIO.new).run
      Dir.children("#{root}/ruby").sort.to_h { |name| [name, File.binread("#{root}/ruby/#{name}")] }
    end
  end

  # LLVM's DLL is needed by the driver alone, needs the driver in turn, and
  # Windows' DLL isn't in Mesa's folder.
  def test_it_copies_mesas_opengl_its_driver_and_what_they_need_of_the_folder
    dlls = {
      "opengl32.dll" => image(imports: %w[libgallium_wgl.dll KERNEL32.dll]),
      "libgallium_wgl.dll" => image(imports: %w[libLLVM.dll]),
      "libLLVM.dll" => image(imports: %w[libgallium_wgl.dll]),
      "unneeded.dll" => image,
    }

    assert_equal dlls.except("unneeded.dll").sort.to_h, gather(dlls)
    assert_match(/^libLLVM.dll: copied from /, @out.string)
  end

  def test_a_dll_that_the_program_has_stays
    dlls = { "opengl32.dll" => image(imports: %w[zlib1.dll]), "libgallium_wgl.dll" => image, "zlib1.dll" => image }

    assert_equal "ruby's", gather(dlls, present: { "zlib1.dll" => "ruby's" }).fetch("zlib1.dll")
    assert_match(/^zlib1.dll: already in /, @out.string)
  end

  def test_a_folder_without_mesas_driver_fails
    error = assert_raises(WindowsChecks::Failure) { gather({ "opengl32.dll" => image }) }

    assert_match(%r{mesa/libgallium_wgl.dll is missing\z}, error.message)
  end
end
