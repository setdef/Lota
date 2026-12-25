# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/linux_packages/setup"
require "socket"

# What LinuxPackages runs, for real: CMake on a package laid out as Ubuntu
# lays one out, the script that starts Xvfb, the commands that ask a
# computer what it has, and Setup as bin/setup starts it.
class LinuxPackagesProgramsTest < Minitest::Test
  include TreeHelper

  # An ar archive with one file, as ar(5) lays it out.
  def ar(name, content)
    header = format("%-16s%-12d%-6d%-6d%-8s%-10d`\n", "#{name}/", 0, 0, 0, "100644", content.bytesize)
    "!<arch>\n#{header}".b + content + ("\n" * (content.bytesize % 2))
  end

  def test_cmake_unpacks_a_package_and_the_archive_in_it
    in_tree do |dir|
      write(dir, "contents/usr/bin/true", "ELF")
      run!(File.join(dir, "contents"), "cmake", "-E", "tar", "cf", "#{dir}/made.tar.zst", "--zstd", ".")
      File.binwrite(write(dir, "x.deb"), ar("data.tar.zst", File.binread(File.join(dir, "made.tar.zst"))))
      FileUtils.mkdir_p([File.join(dir, "package"), File.join(dir, "root")])

      assert_predicate LinuxPackages::UNPACK.call(File.join(dir, "x.deb"), File.join(dir, "package")).last, :success?
      assert_predicate LinuxPackages::UNPACK.call(File.join(dir, "package/data.tar.zst"), File.join(dir, "root")).last, :success?
      assert_equal "ELF", File.read(File.join(dir, "root/usr/bin/true"))
    end
  end

  def test_a_command_answers_what_it_printed_and_its_status
    output, status = LinuxPackages::Computer::RUN.call({ "SAID" => "libffi" }, "sh", "-c", "echo $SAID; exit 3")

    assert_equal ["libffi\n", 3], [output, status.exitstatus]
  end

  # Xvfb runs usr/bin/xkbcomp, which is in the packages' folder.
  def test_xvfb_starts_in_the_packages_folder_with_its_keyboards_files
    in_tree do |root|
      File.chmod(0o755, write(root, "usr/bin/Xvfb", "#!/bin/sh\npwd\necho \"$@\"\n"))
      script = write(root, "Xvfb", "#!/bin/sh\n#{format(LinuxPackages::Links::SCRIPTS.fetch('Xvfb'), root:)}")

      assert_equal "#{root}\n-xkbdir #{root}/usr/share/X11/xkb :300 -screen 0\n",
        run!(root, "sh", script, ":300", "-screen", "0")
    end
  end

  # A server on this machine that answers one request with 404, and its port.
  def serve_nothing
    server = TCPServer.new("127.0.0.1", 0)
    Thread.new do
      client = server.accept
      while (line = client.gets) && line != "\r\n"; end
      client.write("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
      client.close
    rescue IOError
      nil
    end
    yield server.addr[1]
  ensure
    server.close
  end

  # In a checkout whose lock pins a package nobody has.
  def test_setup_ends_with_what_went_wrong
    serve_nothing do |port|
      in_tree do |dir|
        write(dir, LinuxPackages::LOCK, "http://127.0.0.1:#{port}/\n#{'0' * 64} 1 1 pool/x.deb\n")
        %w[dpkg-query apt-packages].each { |name| File.chmod(0o755, write(dir, "bin/#{name}", "#!/bin/sh\necho xvfb\n")) }
        environment = { "PATH" => "#{dir}/bin:#{ENV.fetch('PATH')}", "XDG_CACHE_HOME" => "#{dir}/cache" }
        output, status = Open3.capture2e(environment, RbConfig.ruby, "-r", File.join(ROOT, "tasks/linux_packages/setup.rb"),
          "-e", "LinuxPackages::Setup.start", chdir: dir)

        refute_predicate status, :success?
        assert_match(/^❌ /, output)
      end
    end
  end

  # What bin/apt-packages lock leaves out, because a computer with a
  # compiler and mise's tools has it or because no build runs it.
  def test_the_lock_pins_every_package_of_the_lists_but_those_it_leaves_out
    names = LinuxPackages.new(lock: File.join(ROOT, LinuxPackages::LOCK), cache: "cache")
      .packages.map { |package| package.path[/\A[^_]+/] }
    listed, = Open3.capture2(File.join(ROOT, "bin/apt-packages"), "list", "build", "display")

    assert_equal %w[autoconf automake build-essential cmake git libtool], listed.split - names
  end
end
