# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/linux_packages"
require "digest"
require "stringio"

# LinuxPackages downloads the packages a lock pins and unpacks them, here
# two of the test's own, each laid out as Ubuntu lays one out, and
# answered with no network.
class LinuxPackagesTest < Minitest::Test
  include TreeHelper

  ARCHIVE = "https://packages.test/20261220T000000Z/"
  XVFB = "pool/x/xvfb_21.1.4_amd64.deb"
  CXX = "pool/l/libc++-dev_1_amd64.deb"

  # Makes the package +path+ under +dir+, holding +files+, and symbolic
  # +links+ by the path each has there.
  def package(dir, path, files, links = {})
    contents = File.join(dir, "contents", File.basename(path))
    files.each { |name, content| write(contents, name, content) }
    links.each do |name, target|
      FileUtils.mkdir_p(File.dirname(File.join(contents, name)))
      File.symlink(target, File.join(contents, name))
    end
    run!(contents, "cmake", "-E", "tar", "cf", "#{contents}.tar.zst", "--zstd", ".")
    archive("data.tar.zst", File.binread("#{contents}.tar.zst"))
  end

  # An ar archive with one file, as ar(5) lays it out. macOS's ar makes one
  # of its own kind.
  def archive(name, content)
    header = format("%-16s%-12d%-6d%-6d%-8s%-10d`\n", "#{name}/", 0, 0, 0, "100644", content.bytesize)
    "!<arch>\n#{header}".b + content + ("\n" * (content.bytesize % 2))
  end

  # The packages a test unpacks, by their paths in the archive.
  def ubuntu(dir)
    {
      XVFB => package(dir, XVFB, "usr/bin/Xvfb" => "ELF\0/usr/bin\0/usr/bin/true\0",
        "usr/bin/xkbcomp" => "ELF\0/usr/share/X11/xkb\0"),
      CXX => package(dir, CXX, {
        "usr/lib/pkgconfig/c.pc" => "prefix=/usr\nroot=/usrlocal\nLibs: -L/usr/lib -lc\n",
        "etc/fonts/fonts.conf" => "<dir>/usr/share/fonts</dir>",
        "lib/libc.so.1" => "library",
      }, "usr/lib/libc.so" => "/lib/libc.so.1", "usr/lib/libc.so.0" => "libc.so"),
    }
  end

  # A LinuxPackages whose lock pins +debs+, whose network has them, and the
  # URLs it asked for.
  def pinned(dir, debs, sums: debs.transform_values { |deb| Digest::SHA256.hexdigest(deb) })
    lock = write(dir, "jammy.lock", "# comment\n#{ARCHIVE}\n#{sums.map { |path, sum| "#{sum}  #{path}\n" }.join}")
    asked = Queue.new
    transport = lambda do |uri|
      asked << uri.to_s
      response = Net::HTTPOK.new("1.1", "200", "OK")
      response.instance_variable_set(:@read, true)
      response.body = debs.fetch(uri.to_s.delete_prefix(ARCHIVE).gsub("%2B", "+"))
      response
    end
    [LinuxPackages.new(lock:, cache: File.join(dir, "cache"), out: StringIO.new, transport:), asked]
  end

  def test_the_packages_are_unpacked_into_one_folder_where_their_paths_lead
    in_tree do |dir|
      packages, asked = pinned(dir, ubuntu(dir))
      root = packages.unpack

      assert_equal ["#{ARCHIVE}pool/l/libc%2B%2B-dev_1_amd64.deb", ARCHIVE + XVFB], Array.new(2) { asked.pop }.sort
      assert_equal "library", File.read(File.join(root, "usr/lib/libc.so"))
      assert_equal "libc.so", File.readlink(File.join(root, "usr/lib/libc.so.0"))
      assert_equal "prefix=#{root}/usr\nroot=/usrlocal\nLibs: -L#{root}/usr/lib -lc\n",
        File.read(File.join(root, "usr/lib/pkgconfig/c.pc"))
      assert_equal "<dir>#{root}/usr/share/fonts</dir>", File.read(File.join(root, "etc/fonts/fonts.conf"))
      assert_equal [File.basename(root)], Dir.children(File.join(dir, "cache")) - [".lock"]
    end
  end

  def test_xvfb_and_xkbcomp_find_the_keyboards_files_from_the_folders_they_run_in
    in_tree do |dir|
      packages, = pinned(dir, ubuntu(dir))
      programs = File.join(packages.unpack, "usr/bin")

      assert_equal "ELF\0usr/bin\0\0/usr/bin/true\0", File.read(File.join(programs, "Xvfb"))
      assert_equal "ELF\0.#{"\0" * 18}", File.read(File.join(programs, "xkbcomp"))
    end
  end

  def test_packages_unpacked_already_are_not_downloaded_again
    in_tree do |dir|
      packages, asked = pinned(dir, ubuntu(dir))
      2.times { packages.unpack }

      assert_equal 2, asked.size
    end
  end

  def test_a_package_with_another_sha256_is_refused_and_leaves_nothing_to_build_with
    in_tree do |dir|
      debs = ubuntu(dir)
      packages, = pinned(dir, debs, sums: { XVFB => "0" * 64 })
      error = assert_raises(LinuxPackages::Failure) { packages.unpack }

      assert_includes error.message, "not the #{'0' * 64} tasks/apt/jammy.lock records"
      refute File.exist?(packages.root)
    end
  end

  def test_a_package_cmake_cannot_unpack_is_refused
    in_tree do |dir|
      packages, = pinned(dir, { XVFB => "not an archive" })

      assert_includes assert_raises(LinuxPackages::Failure) { packages.unpack }.message, "cmake can't unpack"
    end
  end

  def test_a_program_without_the_path_it_should_have_is_refused
    in_tree do |dir|
      packages, = pinned(dir, { XVFB => package(dir, XVFB, "usr/bin/Xvfb" => "ELF") })

      assert_includes assert_raises(LinuxPackages::Failure) { packages.unpack }.message, "doesn't name /usr/bin"
    end
  end

  # The compiler and its C library are the computer's, since another
  # system's beside them would break every build.
  def test_the_lock_pins_packages_of_ubuntus_archive_and_neither_a_compiler_nor_a_c_library
    packages = LinuxPackages.new(lock: File.join(ROOT, LinuxPackages::LOCK), cache: "cache").packages
    names = packages.map { |package| package.path[/\A[^_]+/] }

    packages.each do |package|
      assert_match(/\A\h{64}\z/, package.sha256)
      assert_match(%r{\Ahttps://snapshot\.ubuntu\.com/ubuntu/\d{8}T\d{6}Z/pool/\S+\.deb\z}, package.url)
    end

    assert_empty names & %w[gcc g++ binutils libc6 libc6-dev libgcc-s1 libstdc++6 linux-libc-dev]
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
