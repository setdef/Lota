# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/native_format"

# What NativeFormat asks its tools to do to a binary, and what it reads from
# their answers. A stand-in answers for otool, lipo, codesign,
# install_name_tool, readelf, patchelf, strip, xcode-select, and the
# compiler, so every system tests every format; rake package:check and the
# Windows job run the real tools on real binaries.
module NativeFormatTools
  include TreeHelper
  include ReplacedMethod

  # Runs the block while the tools answer what the block +answer+ gives each
  # command, and answers the commands they were given.
  def with_tools(answer = -> (*) { "" }, &)
    ran = []
    replacing(NativeFormat, :run!, -> (*command) do
      ran << command
      answer.call(*command)
    end, &)
    ran
  end

  # What a file +path+ under +root+ is, once written.
  def file(root, path, text = "") = write(root, path, text)
end

class NativeFormatHostTest < Minitest::Test
  include NativeFormatTools

  def test_each_host_has_its_format_and_gem_platform
    assert_instance_of NativeFormat::ELF, NativeFormat.for("linux-gnu")
    assert_instance_of NativeFormat::PE, NativeFormat.for("mingw32")
    assert_instance_of NativeFormat::MachO, NativeFormat.for("darwin25")
    assert_instance_of NativeFormat.for(RbConfig::CONFIG["host_os"]).class, NativeFormat.host
    assert_equal "arm64-darwin", NativeFormat::MachO.new.platform
    assert_equal "#{RbConfig::CONFIG.fetch('host_cpu')}-linux-gnu", NativeFormat::ELF.new.platform
    assert_equal %w[frameworks libraries libraries],
      [NativeFormat::MachO, NativeFormat::ELF].map { |format| format.new.directory } + [NativeFormat::PE::DIRECTORY]
  end

  def test_only_pe_has_a_binary_beside_the_bundle
    assert_empty NativeFormat::MachO.new.companions("native.bundle")
    assert_empty NativeFormat::ELF.new.companions("native.so")
  end
end

class NativeFormatRunTest < Minitest::Test
  include NativeFormatTools

  Status = Struct.new(:success?)

  def running(answer, &) = replacing(Open3, :capture2e, answer, &)

  def test_a_command_answers_what_it_printed
    running(-> (*command) { [command.join(" "), Status.new(true)] }) do
      assert_equal "otool -L a", NativeFormat.run!("otool", "-L", "a")
    end
  end

  def test_a_command_that_fails_or_is_missing_is_named
    running(-> (*) { ["no such file", Status.new(false)] }) do
      error = assert_raises(NativeFormat::Failure) { NativeFormat.run!("otool", "-L", "a") }
      assert_equal "otool -L a failed:\nno such file", error.message
    end
    running(-> (*) { raise Errno::ENOENT, "otool" }) do
      error = assert_raises(NativeFormat::Failure) { NativeFormat.run!("otool") }
      assert_equal "otool is not installed (No such file or directory - otool); bin/setup installs what the build needs",
        error.message
    end
  end
end

class NativeFormatMachOTest < Minitest::Test
  include NativeFormatTools

  FORMAT = NativeFormat::MachO.new

  # What otool -l prints of each rpath.
  def rpath_commands(*rpaths)
    rpaths.map { |rpath| "          cmd LC_RPATH\n      cmdsize 40\n         path #{rpath} (offset 12)\n" }.join
  end

  # What otool -L prints: the file, then each library it needs.
  def libraries(binary, *names)
    "#{binary}:\n" + names.map { |name| "\t#{name} (compatibility version 1.0.0, current version 1.0.0)\n" }.join
  end

  # otool as it answers for binaries whose rpaths and libraries +binaries+
  # has, by name.
  def otool(binaries)
    lambda do |_otool, flag, path|
      rpaths, names = binaries.fetch(File.basename(path))
      (flag == "-l") ? rpath_commands(*rpaths) : libraries(path, *names)
    end
  end

  # A gem's lib/lota with a bundle that loads SDL3.framework and
  # libogg.dylib, which the framework loads too, and names a library no rpath
  # resolves.
  def gem(root)
    bundle = file(root, "lota/native.bundle")
    file(root, "lota/frameworks/SDL3.framework/Versions/A/SDL3")
    file(root, "lota/frameworks/libogg.dylib")
    framework, ogg = "@rpath/SDL3.framework/Versions/A/SDL3", "@rpath/libogg.dylib"
    binaries = {
      "native.bundle" => [
        ["@loader_path/frameworks", "/opt/lib"],
        [framework, ogg, "@rpath/libasan.dylib", "/usr/lib/libSystem.B.dylib"],
      ],
      "SDL3" => [
        ["@executable_path/../Frameworks"],
        ["@rpath/SDL3.framework/Versions/A/SDL3", "@rpath/libogg.dylib", "@rpath/libogg.dylib"],
      ],
      "libogg.dylib" => [[], ["@rpath/libogg.dylib"]],
    }
    [bundle, binaries]
  end

  def test_the_bundles_dependencies_are_what_its_rpaths_resolve_each_once_as_it_is_packaged
    in_tree do |root|
      bundle, binaries = gem(root)

      with_tools(otool(binaries)) do
        assert_equal %w[frameworks/SDL3.framework frameworks/libogg.dylib], FORMAT.dependencies(bundle)
      end
    end
  end

  def test_an_rpath_that_is_not_relative_and_a_library_the_gem_lacks_escape_it
    in_tree do |root|
      bundle, binaries = gem(root)

      with_tools(otool(binaries)) do
        rpaths = ["rpath /opt/lib of native.bundle", "rpath @executable_path/../Frameworks of SDL3"]
        assert_equal rpaths + ["@rpath/libasan.dylib resolves outside #{root}"], FORMAT.escapes(bundle, root)
      end
    end
  end

  def test_staging_the_bundle_leaves_it_the_gems_frameworks_alone_and_signs_it
    ran = with_tools(-> (*command) { (command.first == "otool") ? rpath_commands("/old", "@loader_path/x") : "" }) do
      FORMAT.stage_bundle("native.bundle")
    end

    relative = "@loader_path/frameworks"
    renamed = %w[install_name_tool -delete_rpath /old -delete_rpath @loader_path/x -add_rpath]
    signed = ["codesign --force --sign - native.bundle", "codesign --verify --strict --verbose=2 native.bundle"]
    assert_equal ["otool -l native.bundle", [*renamed, relative, "native.bundle"].join(" "), *signed],
      ran.map { |command| command.join(" ") }
  end

  # A universal SDL3.framework with its headers and an rpath outside it.
  def framework(root)
    source = File.join(root, "SDL3.framework")
    file(source, "Versions/A/SDL3", "universal")
    file(source, "Versions/A/Headers/SDL.h")
    file(source, "Versions/A/Resources/CMake/SDL3Config.cmake")
    file(source, "Versions/A/Resources/Info.plist")
    source
  end

  def test_staging_a_framework_copies_its_version_thinned_without_headers_and_signed
    in_tree do |root|
      source = framework(root)
      stage = File.join(root, "stage")
      answer = lambda do |tool, first, *|
        next "x86_64 arm64\n" if tool == "lipo" && first == "-archs"

        (tool == "otool") ? rpath_commands("/Library/Frameworks") : ""
      end
      staged = nil

      ran = with_tools(answer) { staged = FORMAT.stage_library(stage, "frameworks", source) }

      version = File.join(stage, "frameworks/SDL3.framework/Versions/A")
      binary = File.join(version, "SDL3")
      assert_equal %w[frameworks/SDL3.framework/Versions/A/Resources/Info.plist frameworks/SDL3.framework/Versions/A/SDL3],
        staged.sort
      assert_includes ran, ["lipo", binary, "-thin", "arm64", "-output", binary]
      assert_includes ran, ["install_name_tool", "-delete_rpath", "/Library/Frameworks", binary]
      assert_includes ran, ["codesign", "--force", "--sign", "-", version]
    end
  end

  def test_a_thin_framework_with_relative_rpaths_is_only_signed
    in_tree do |root|
      answer = -> (tool, *) { (tool == "lipo") ? "arm64\n" : "" }

      ran = with_tools(answer) { FORMAT.stage_library(File.join(root, "stage"), "frameworks", framework(root)) }

      assert_equal %w[lipo otool codesign codesign], ran.map(&:first)
      assert_equal "-archs", ran.first[1]
    end
  end

  def test_a_framework_that_holds_a_symlink_is_refused
    in_tree do |root|
      source = framework(root)

      replacing(File, :symlink?, -> (path) { path.end_with?("Info.plist") }) do
        with_tools(-> (tool, *) { (tool == "lipo") ? "arm64\n" : "" }) do
          error = assert_raises(NativeFormat::Failure) { FORMAT.stage_library(File.join(root, "stage"), "frameworks", source) }
          assert_equal "SDL3.framework holds a symlink, Resources/Info.plist", error.message
        end
      end
    end
  end

  def test_verifying_checks_the_bundles_signature_and_each_frameworks
    in_tree do |root|
      bundle, binaries = gem(root)
      said = nil

      answer = -> (tool, *arguments) { (tool == "otool") ? otool(binaries).call(tool, *arguments) : "" }
      ran = with_tools(answer) { said = FORMAT.verify(bundle) }

      assert_equal "3 signatures verify", said
      versions = %w[SDL3.framework libogg.dylib].map { |name| File.join(root, "lota/frameworks", name, "Versions/A") }
      assert_equal [bundle, *versions], ran.select { |command| command.first == "codesign" }.map(&:last)
    end
  end

  def test_a_runs_report_of_what_it_loaded_is_asked_of_dyld
    assert_equal({ "DYLD_PRINT_LIBRARIES" => "1" }, FORMAT.report_environment)
    assert_equal "", FORMAT.report_libraries
    assert_equal "frameworks/SDL3.framework/**", FORMAT.annotation("frameworks/SDL3.framework")
  end

  def test_the_toolchain_is_xcodes_and_no_library_directories_are_needed
    with_tools(-> (*) { "/Applications/Xcode.app/Contents/Developer\n" }) do
      assert_equal ["/Applications/Xcode.app/Contents/Developer/"], FORMAT.toolchain
    end
    assert_empty FORMAT.library_directories
  end
end

class NativeFormatELFTest < Minitest::Test
  include NativeFormatTools

  FORMAT = NativeFormat::ELF.new

  # What readelf --dynamic prints for the sonames +needed+ and the RUNPATH
  # +runpath+.
  def dynamic(needed, runpath)
    needed.map { |name| " 0x0000000000000001 (NEEDED)             Shared library: [#{name}]\n" }.join +
      (runpath ? " 0x000000000000001d (RUNPATH)            Library runpath: [#{runpath}]\n" : "")
  end

  # readelf as it answers for binaries whose needs and RUNPATH +binaries+
  # has, by name.
  def readelf(binaries)
    -> (_readelf, _flag, path) { dynamic(*binaries.fetch(File.basename(path))) }
  end

  # A gem's bundle that needs libSDL3 and libogg, which libSDL3 needs too,
  # glibc, and a library nothing resolves.
  def gem(root)
    bundle = file(root, "lota/native.so")
    file(root, "lota/libraries/libSDL3.so.0")
    file(root, "lota/libraries/libogg.so.0")
    binaries = {
      "native.so" => [%w[libSDL3.so.0 libogg.so.0 libc.so.6 libasan.so.8], "$ORIGIN/libraries:/opt/lib"],
      "libSDL3.so.0" => [%w[libogg.so.0], "$ORIGIN"],
      "libogg.so.0" => [%w[libm.so.6], nil],
    }
    [bundle, binaries]
  end

  def test_the_bundles_dependencies_are_what_its_relative_rpaths_resolve_each_once
    in_tree do |root|
      bundle, binaries = gem(root)

      with_tools(readelf(binaries)) do
        assert_equal %w[libraries/libSDL3.so.0 libraries/libogg.so.0], FORMAT.dependencies(bundle)
      end
    end
  end

  def test_an_absolute_rpath_and_a_library_the_gem_lacks_escape_it
    in_tree do |root|
      bundle, binaries = gem(root)

      with_tools(readelf(binaries)) do
        assert_equal ["rpath /opt/lib of native.so", "libasan.so.8 resolves outside #{root}"], FORMAT.escapes(bundle, root)
      end
    end
  end

  def test_staging_points_the_bundle_and_each_library_at_the_gems_own
    in_tree do |root|
      source = file(root, "build/libogg.so.0", "library")
      stage = File.join(root, "stage")
      staged = nil

      ran = with_tools do
        FORMAT.stage_bundle("native.so")
        staged = FORMAT.stage_library(stage, "libraries", source)
      end

      target = File.join(stage, "libraries/libogg.so.0")
      assert_equal ["libraries/libogg.so.0"], staged
      assert_equal "library", File.read(target)
      bundled = ["patchelf --set-rpath $ORIGIN/libraries native.so"]
      library = ["strip --strip-debug #{target}", "patchelf --set-rpath $ORIGIN #{target}"]
      assert_equal bundled + library, ran.map { |command| command.join(" ") }
    end
  end

  def test_nothing_is_signed_and_the_guard_reports_what_a_run_mapped
    assert_equal "nothing signed on Linux", FORMAT.verify("native.so")
    assert_equal "libraries/libogg.so.0", FORMAT.annotation("libraries/libogg.so.0")
    assert_empty FORMAT.report_environment
    assert_includes FORMAT.report_libraries, "/proc/self/maps"
    assert_equal ["/usr/"], FORMAT.toolchain
    assert_empty FORMAT.library_directories
    output = "ready\nlota-package-check: mapped /gems/libogg.so.0\n"
    assert_equal ["/gems/libogg.so.0"], FORMAT.loaded(output)
    assert_equal "ready\n", FORMAT.printed(output)
    assert_equal ["/gems/libogg.so.0"], FORMAT.ours(output)
  end
end
