# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "linux_packages/symbolic_links"
require_relative "../../tasks/linux_packages"
require "digest"
require "stringio"

# LinuxPackages downloads the packages a lock pins and unpacks them, here
# two of the test's own, answered with no network and unpacked by a stand-in
# for CMake (linux_packages/programs_test.rb has the real one).
class LinuxPackagesTest < Minitest::Test
  include TreeHelper

  ARCHIVE = "https://packages.test/20261220T000000Z/"
  XVFB = "pool/x/xvfb_21.1.4_amd64.deb"
  CXX = "pool/l/libc++-dev_1_amd64.deb"
  Status = Struct.new(:success?)

  # What each package holds: files by their paths, and links by theirs.
  CONTENTS = {
    XVFB => { files: { "usr/bin/Xvfb" => "ELF\0/usr/bin\0/usr/bin/true\0", "usr/bin/xkbcomp" => "ELF\0/usr/share/X11/xkb\0" } },
    CXX => {
      files: {
        "usr/lib/pkgconfig/c.pc" => "prefix=/usr\nroot=/usrlocal\nLibs: -L/usr/lib -lc\n",
        "etc/fonts/fonts.conf" => "<dir>/usr/share/fonts</dir>",
        "lib/libc.so.1" => "library",
      },
      links: { "usr/lib/libc.so" => "/lib/libc.so.1", "usr/lib/libc.so.0" => "libc.so" },
    },
  }.freeze

  # Unpacks a package's archive into a data.tar.zst, and that into what
  # +contents+ says the package holds, as CMake would.
  def unpacks(contents, links)
    lambda do |archive, folder|
      if archive.end_with?(".deb")
        write(folder, "data.tar.zst")
      else
        held = contents.fetch(File.basename(File.dirname(archive), ".part"))
        held.fetch(:files).each { |name, content| File.binwrite(write(folder, name), content) }
        held.fetch(:links, {}).each { |name, target| links.symlink(target, write(folder, name)) }
      end
      ["", Status.new(true)]
    end
  end

  # What answers a request with the path it asked for, as the package.
  def transport(asked)
    lambda do |uri|
      asked << uri.to_s
      response = Net::HTTPOK.new("1.1", "200", "OK")
      response.instance_variable_set(:@read, true)
      response.body = uri.to_s.delete_prefix(ARCHIVE).gsub("%2B", "+")
      response
    end
  end

  # A LinuxPackages in +dir+ whose lock pins +contents+' packages, by +sums+,
  # what it asked the network for, and what it said.
  def pinned(dir, contents: CONTENTS, sums: contents.keys.to_h { |path| [path, Digest::SHA256.hexdigest(path)] }, unpacks: nil)
    lock = write(dir, "jammy.lock", "# comment\n#{ARCHIVE}\n#{sums.map { |path, sum| "#{sum} 1500000 4000001 #{path}\n" }.join}")
    links = SymbolicLinks.new
    asked = Queue.new
    said = StringIO.new
    unpacks ||= unpacks(contents.transform_keys { |path| File.basename(path) }, links)
    packages = LinuxPackages.new(lock:, cache: File.join(dir, "cache"), out: said, transport: transport(asked), unpacks:, links:)
    [packages, asked, said]
  end

  def test_the_packages_are_unpacked_into_one_folder_where_their_paths_lead
    in_tree do |dir|
      packages, asked = pinned(dir)
      root = packages.unpack

      assert_equal ["#{ARCHIVE}pool/l/libc%2B%2B-dev_1_amd64.deb", ARCHIVE + XVFB], Array.new(2) { asked.pop }.sort
      assert_equal "#{root}/lib/libc.so.1", File.read(File.join(root, "usr/lib/libc.so"))
      assert_equal "libc.so", File.read(File.join(root, "usr/lib/libc.so.0"))
      assert_equal [File.basename(root)], Dir.children(File.join(dir, "cache")) - [".lock"]
    end
  end

  def test_what_names_a_path_in_the_packages_names_it_in_their_folder
    in_tree do |dir|
      root = pinned(dir).first.unpack

      assert_equal "prefix=#{root}/usr\nroot=/usrlocal\nLibs: -L#{root}/usr/lib -lc\n",
        File.read(File.join(root, "usr/lib/pkgconfig/c.pc"))
      assert_equal "<dir>#{root}/usr/share/fonts</dir>", File.read(File.join(root, "etc/fonts/fonts.conf"))
    end
  end

  def test_xvfb_and_xkbcomp_find_the_keyboards_files_from_the_folders_they_run_in
    in_tree do |dir|
      programs = File.join(pinned(dir).first.unpack, "usr/bin")

      assert_equal "ELF\0usr/bin\0\0/usr/bin/true\0", File.binread(File.join(programs, "Xvfb"))
      assert_equal "ELF\0.#{"\0" * 18}", File.binread(File.join(programs, "xkbcomp"))
    end
  end

  def test_before_it_downloads_it_says_how_much_and_how_much_that_takes_unpacked
    in_tree do |dir|
      packages, _asked, said = pinned(dir)
      packages.unpack

      assert_equal "Downloading 2 Ubuntu packages, 3 MB, which take 9 MB unpacked in #{packages.root}\n", said.string
    end
  end

  def test_packages_unpacked_already_are_not_downloaded_again
    in_tree do |dir|
      packages, asked = pinned(dir)
      2.times { packages.unpack }

      assert_equal 2, asked.size
    end
  end

  def test_a_package_with_another_sha256_is_refused_and_leaves_nothing_to_build_with
    in_tree do |dir|
      packages, = pinned(dir, sums: { XVFB => "0" * 64 })
      error = assert_raises(LinuxPackages::Failure) { packages.unpack }

      assert_includes error.message, "#{ARCHIVE}#{XVFB} has SHA-256"
      assert_includes error.message, "not the #{'0' * 64} tasks/apt/jammy.lock records"
      refute File.exist?(packages.root)
    end
  end

  def test_a_package_cmake_cannot_unpack_is_refused
    in_tree do |dir|
      packages, = pinned(dir, unpacks: -> (*) { ["not an archive", Status.new(false)] })
      error = assert_raises(LinuxPackages::Failure) { packages.unpack }

      assert_match(/cmake can't unpack .+: not an archive/, error.message)
    end
  end

  def test_a_program_without_the_path_it_should_have_is_refused
    in_tree do |dir|
      packages, = pinned(dir, contents: { XVFB => { files: { "usr/bin/Xvfb" => "ELF" } } })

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
      assert_operator package.size, :>, 0
    end

    assert_empty names & %w[gcc g++ binutils libc6 libc6-dev libgcc-s1 libstdc++6 linux-libc-dev]
  end
end
