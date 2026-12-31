# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../pe_image"
require_relative "../../../tasks/windows_checks/dll_closure"
require "stringio"

# The closure check over small PE images, with folders in place of Windows'
# and Ruby's. The Windows checks run it on the real ones.
class DLLClosureTest < Minitest::Test
  include TreeHelper
  include PEImage

  RUBY = "x64-ucrt-ruby410.dll"

  # Checks a folder with the extension +native+, +preload+, and +libraries+.
  # Fiddle opens this process in place of kernel32.dll, which has Ruby's C
  # functions on every system.
  def check(native, preload: image(imports: %w[KERNEL32.dll]), libraries: { "SDL3.dll" => image(imports: %w[KERNEL32.dll]) })
    in_tree do |root|
      files = { "lota/native.so" => native, "lota/preload.so" => preload }
      files.merge!(libraries.transform_keys { |name| "lota/libraries/#{name}" })
      files["ruby/#{RUBY}"] = files["windows/KERNEL32.dll"] = ""
      files.each { |path, bytes| File.binwrite(write(root, path), bytes) }
      out = StringIO.new
      WindowsChecks::DLLClosure.new(lota: "#{root}/lota", ruby: RUBY, ruby_folder: "#{root}/ruby",
        system: "#{root}/windows", kernel32: nil, out:).run
      out.string
    end
  end

  def test_a_binary_may_import_windows_rubys_and_lotas_dlls
    native = image(imports: ["KERNEL32.dll", RUBY, "SDL3.dll", "api-ms-win-crt-heap-l1-1-0.dll"], functions: { RUBY => %w[lota_only] })

    said = check(native)

    assert_match(/^  KERNEL32.dll \(Windows'\)$/, said)
    assert_match(/^  #{RUBY} \(Ruby's\)$/, said)
    assert_match(/^  SDL3.dll \(Lota's\)$/, said)
    assert_match(/^  api-ms-win-crt-heap-l1-1-0.dll \(Windows'\)$/, said)
    assert_match(/^  1 functions from #{RUBY}$/, said)
  end

  def test_a_dll_that_nobody_has_fails_whichever_binary_imports_it
    native = image(imports: %w[libstdc++-6.dll])

    error = assert_raises(WindowsChecks::Failure) do
      check(native, preload: image(imports: %w[libgcc.dll]), libraries: { "SDL3.dll" => image(imports: %w[helper.dll]) })
    end

    assert_equal "libstdc++-6.dll, which native.so imports, is neither Windows', Ruby's, nor Lota's\n" \
      "libgcc.dll, which preload.so imports, is neither Windows', Ruby's, nor Lota's\n" \
      "helper.dll, which SDL3.dll imports, is neither Windows', Ruby's, nor Lota's", error.message
  end

  def test_a_function_of_windows_taken_from_rubys_dll_fails
    native = image(imports: [RUBY], functions: { RUBY => %w[lota_only rb_define_method] })

    error = assert_raises(WindowsChecks::Failure) { check(native) }

    assert_equal "native.so imports rb_define_method, a function of Windows', from #{RUBY}", error.message
  end
end
