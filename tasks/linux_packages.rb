# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "digest"
require "fileutils"
require "open3"
require_relative "source_archive"

# The Ubuntu packages of tasks/apt, for a Linux computer that lacks them and
# whose user can't install any: the ones tasks/apt/jammy.lock pins, unpacked
# into a folder of the user's.
#
# They are Ubuntu 22.04's, since Lota's Linux gems are built there, so SDL
# finds the same headers here as in CI. They are unpacked once, into a
# folder of +cache+ that every checkout shares, and each checkout finds them
# through its LinuxPackages::Links.
#
# A folder isn't where the packages expect to be, so #relocate changes what
# would lead out of it: symbolic links, pkg-config's files, fontconfig's,
# and the paths that Xvfb compiles its keyboard's map with (RELATIVE).
class LinuxPackages
  # Raised when the packages can't be had.
  class Failure < StandardError; end

  # One package: where it is downloaded from, where it goes, and its SHA-256,
  # as SourceArchive reads them, and its size and its size unpacked, in bytes.
  Package = Data.define(:url, :path, :sha256, :size, :unpacked)

  # The packages' pins, in a checkout.
  LOCK = "tasks/apt/jammy.lock"

  # Unpacks an archive into a folder, and answers what it printed and its
  # status. CMake, which mise installs, reads an Ubuntu package and what is
  # in one, where a Linux may have neither dpkg nor zstd.
  UNPACK = -> (archive, folder) { Open3.capture2e("cmake", "-E", "tar", "xf", archive, chdir: folder) }

  # How many packages download and unpack at once.
  THREADS = 16

  # The programs with a path compiled in that no option of theirs changes,
  # and the relative one each gets instead. Links starts Xvfb in root, where
  # Xvfb runs usr/bin/xkbcomp. It has xkbcomp move to the folder of the
  # keyboards' files, so there the path is a dot.
  RELATIVE = {
    "usr/bin/Xvfb" => ["/usr/bin", "usr/bin"],
    "usr/bin/xkbcomp" => ["/usr/share/X11/xkb", "."],
  }.freeze

  # [lock] The file that pins them.
  # [cache] The folder every checkout shares.
  # [out] Where it says what it does.
  # [transport] What SourceArchive downloads with; tests pass one that
  #   answers without the network.
  # [unpacks] What unpacks an archive, as UNPACK does.
  # [links] What reads and makes symbolic links, as File does. Windows lets
  #   few users make one, so tests pass another.
  def initialize(lock:, cache:, out: $stdout, transport: Net::HTTP.method(:get_response), unpacks: UNPACK, links: File)
    @lock = lock
    @cache = cache
    @out = out
    @transport = transport
    @unpacks = unpacks
    @links = links
  end

  # The folder this lock's packages are unpacked in, named for the lock and
  # for this file, which changes what it unpacks.
  def root
    @root ||= File.join(@cache, Digest::SHA256.hexdigest(File.binread(@lock) + File.binread(__FILE__))[0, 16])
  end

  # The packages the lock pins. Its first line is the address they come
  # from, and each other line a SHA-256, the two sizes, and a path there.
  def packages
    archive, *lines = File.readlines(@lock, chomp: true).grep_v(/\A#/)
    lines.map do |line|
      sha256, size, unpacked, path = line.split
      Package.new(url: archive + path.gsub("+", "%2B"), path: File.basename(path), sha256:, size: Integer(size),
        unpacked: Integer(unpacked))
    end
  end

  # Downloads and unpacks the packages, unless they are there, and answers
  # root. One checkout does it at a time, and root appears whole or not at
  # all.
  def unpack
    FileUtils.mkdir_p(@cache)
    File.open(File.join(@cache, ".lock"), File::RDWR | File::CREAT, 0o644) do |lock|
      lock.flock(File::LOCK_EX)
      unpack_alone unless File.directory?(root)
    end
    root
  rescue SourceArchive::Failure => e
    raise Failure, e.message
  end

  private def unpack_alone
    pinned = packages
    @out.puts "Downloading #{pinned.size} Ubuntu packages, #{megabytes(pinned.sum(&:size))}, " \
      "which take #{megabytes(pinned.sum(&:unpacked))} unpacked in #{root}"
    staging = "#{root}.part"
    FileUtils.rm_rf(staging)
    FileUtils.mkdir_p(staging)
    queue = pinned.each_with_object(Queue.new) { |package, waiting| waiting << package }.close
    Array.new(THREADS) { extracting(queue, staging) }.each(&:join)
    relocate(staging)
    File.rename(staging, root)
  end

  private def megabytes(bytes) = "#{(bytes / 1e6).ceil} MB"

  private def extracting(queue, staging)
    thread = Thread.new { while (package = queue.pop) do extract(package, staging) end }
    thread.report_on_exception = false
    thread
  end

  # A package is an ar archive with its files in data.tar.zst, or an older
  # one's in data.tar.xz.
  private def extract(package, staging)
    folder = File.join(@cache, "#{package.path}.part")
    FileUtils.mkdir_p(folder)
    SourceArchive.new(package, root: folder, out: @out, transport: @transport, record: LOCK).fetch
    unpack_archive(File.join(folder, package.path), folder)
    unpack_archive(Dir[File.join(folder, "data.tar.*")].fetch(0), staging)
  ensure
    FileUtils.rm_rf(folder)
  end

  private def unpack_archive(archive, folder)
    output, status = @unpacks.call(archive, folder)
    raise Failure, "cmake can't unpack #{archive}: #{output}" unless status.success?
  end

  private def relocate(staging)
    Dir.glob("**/*", base: staging).each do |name|
      path = File.join(staging, name)
      if @links.symlink?(path) then relocate_link(path)
      elsif name.end_with?(".pc", "/fonts.conf") then relocate_text(path)
      end
    end
    RELATIVE.each { |program, (from, to)| relocate_program(File.join(staging, program), from, to) }
  end

  private def relocate_link(path)
    target = @links.readlink(path)
    return unless target.start_with?("/")

    @links.delete(path)
    @links.symlink(File.join(root, target), path)
  end

  # As pkg-config's files and fontconfig's write a path: after an equals
  # sign, a space, a compiler's option, or a tag.
  private def relocate_text(path)
    File.write(path, File.read(path).gsub(%r{(?<=[=\s>]|-I|-L)/usr\b}, "#{root}/usr"))
  end

  # A program holds a path as text that ends in a zero byte, so a shorter
  # path, filled up with zero bytes, fits in its place.
  private def relocate_program(path, from, to)
    program = File.binread(path)
    program.sub!("\0#{from}\0".b, "\0#{to.ljust(from.length, "\0")}\0".b) or raise Failure, "#{path} doesn't name #{from}"
    File.binwrite(path, program)
  end
end
