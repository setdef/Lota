# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "digest"
require "fileutils"
require "open3"
require "tmpdir"
require_relative "jobs"
require_relative "source_archive"

# LÖVE's Linux build, as LÖVE's own Linux CI runs it
# (vendor/love/.github/workflows/main.yml, the Linux job):
# love2d/love-appimage-source's Makefile, pinned at
# vendor/love-appimage-source, which downloads each of LÖVE's dependencies
# at the version it names, builds them from source into its installdir,
# then builds love against them there. Lota's engine links those libraries
# (ext/lota/engine/dependencies_linux.cmake), and the parity harness runs
# that love as its reference, so both run the same SDL, OpenAL
# Soft, and FreeType, as on macOS both load love-apple-dependencies'.
#
# The Makefile downloads as it builds. Lota keeps the two apart, so that
# the gate never needs the network:
#
# - #fetch runs only the Makefile's download rules, in +sources+
#   (vendor/sources/linux, which git ignores), as rake sources:fetch keeps
#   the source archives the precompiled gem carries.
# - #dependencies copies what #fetch downloaded into +root+
#   (tmp/dependencies) and runs the rules that build each library there.
# - #love exports vendor/love's commit into +root+ under the name the
#   Makefile gives its clone of LÖVE, love2d-<commit>, as LÖVE's CI checks
#   LÖVE out there (its "Checkout LÖVE" step), and runs the rule that
#   builds love.
#
# Four things differ from LÖVE's CI. LÖVE is vendor/love's commit, rather
# than a fresh clone; the steps that pack love into an AppImage are left
# out, since the harness runs love from the installdir, as the AppImage's
# own AppRun runs it (love.sh); CMake installs every library in lib, on
# every distribution; and libvorbis and libmodplug are
# configured so that they do not need glibc's libmvec (OVERRIDES), which
# make reads after the Makefile (#make_command), since the Makefile is
# LÖVE's. Everything builds with the CMake the Makefile downloads, 3.30.4,
# as on LÖVE's CI; CMake 4's FindZLIB, for one, cannot read the relative
# ZLIB_ROOT the Makefile gives LÖVE's configure.
#
# A step is skipped when what it made was made from the same Makefile,
# recipe (this file), and compiler, and for love the same commit of LÖVE.
class LinuxBuild
  # Raised when a step fails; its output is in the log.
  class Failure < StandardError; end

  # What the Makefile downloads, by the variable that names each, with the
  # file its download rule makes, from the variable's value: CMake's
  # installer, and each dependency's release.
  DOWNLOADS = {
    "CMAKE_VERSION" => "cmake_install.sh",
    "SDL3_PATH" => "%s/CMakeLists.txt",
    "LIBOGG_FILE" => "%s.tar.gz",
    "LIBVORBIS_FILE" => "%s.tar.gz",
    "LIBTHEORA_FILE" => "%s.tar.gz",
    "ZLIB_PATH" => "%s/configure",
    "OPENAL_PATH" => "%s/CMakeLists.txt",
    "BZIP2_FILE" => "%s.tar.gz",
    "FT_FILE" => "%s.tar.gz",
    "HB_PATH" => "%s/CMakeLists.txt",
    "LIBMODPLUG_FILE" => "%s.tar.gz",
    "LUAJIT_PATH" => "%s/Makefile",
  }.freeze

  # The libraries love links, the prerequisites of the Makefile's rule
  # that configures it: each of LÖVE's dependencies, and LuaJIT, which
  # only love links.
  LIBRARIES = %w[luajit-5.1 modplug freetype openal z theora vorbis ogg SDL3 harfbuzz]
    .map { |name| "installdir/lib/lib#{name}.so" }.freeze

  # The rule that builds love.
  LOVE = "installdir/bin/love"

  # What Lota changes in how the Makefile builds, as a makefile make reads
  # after it.
  #
  # libvorbis 1.3.7's configure builds it with -O3 -ffast-math on Linux
  # (configure.ac:187-190), which defines __FAST_MATH__, under which
  # glibc's headers on x86_64 declare vector versions of sin, cos, and
  # acosf (bits/math-vector.h:27-64). GCC then vectorizes the loops of
  # _ve_envelope_init, vorbis_lpc_to_lsp, and vorbis_lsp_to_curve into
  # calls to them, so libvorbis needs libmvec, which the manylinux policy
  # does not let a gem rely on (NativeFormat::ELF::SYSTEM). The configure
  # appends the CFLAGS it is given to its own (configure.ac:107 and 221), so
  # -U__FAST_MATH__ takes back only that macro: the headers declare
  # nothing, and GCC calls libm's sin, cos, and acosf, with -ffast-math
  # still on for everything else. On arm64, where glibc 2.35 declares no
  # vector math, libvorbis compiles to the same code either way; on
  # x86_64 it decodes Lövetest's and the fixture games' Ogg files to the
  # same samples, byte for byte, as with libmvec.
  #
  # libmodplug 0.8.8.5's configure builds it with -ffast-math too
  # (configure.ac:32), and from GCC 12, which vectorizes at -O2, GCC turns
  # the sin and cos of fastmix.cpp's windowed-FIR table into the same
  # vector calls; GCC 11, which LÖVE's CI builds with, leaves them scalar.
  # Its configure lets autoconf's AC_PROG_CXX choose -g -O2 only when it
  # is given no CXXFLAGS (configure.ac:20 and 32), so the -U goes in
  # CPPFLAGS, which every compile reads after the macros -ffast-math
  # defines, and the optimization stays what it was.
  #
  # CMake installs a library in lib64 on Fedora and openSUSE, where the
  # Makefile and Lota look for it in lib, as Ubuntu's CMake has it.
  #
  # make passes a target's variables on to its prerequisites, so libogg's
  # configure, which the libvorbis rule's prerequisites reach, keeps the
  # Makefile's own. No line needs GNU make 3.82's private, which macOS's
  # make, 3.81, lacks.
  OVERRIDES = <<~MAKE
    override CMAKE_OPTS += -DCMAKE_INSTALL_LIBDIR=lib
    $(LIBVORBIS_FILE)/build/Makefile: override CONFIGURE := CFLAGS=-U__FAST_MATH__ $(CONFIGURE)
    $(LIBOGG_FILE)/build/Makefile: override CONFIGURE := $(CONFIGURE)
    $(LIBMODPLUG_FILE)/build/Makefile: override CONFIGURE := CPPFLAGS=-U__FAST_MATH__ $(CONFIGURE)
  MAKE

  # [makefile] love-appimage-source's Makefile, in its checkout.
  # [sources] Where #fetch downloads (vendor/sources/linux).
  # [root] Where the build goes (tmp/dependencies).
  # [out] Where progress goes; +nil+ means wherever $stdout points.
  # [jobs] How many jobs its builds run at once; +nil+ means Jobs.count
  #   at the time.
  # [pause] Called with the seconds to wait before #fetch tries again;
  #   tests pass a recorder.
  def initialize(makefile:, sources:, root:, out: nil, jobs: nil, pause: -> (seconds) { sleep(seconds) })
    @makefile = File.expand_path(makefile)
    @sources = File.expand_path(sources)
    @root = File.expand_path(root)
    @out = out
    @jobs = jobs
    @pause = pause
  end

  # love-appimage-source's Makefile.
  def makefile
    @makefile
  end

  # The installdir, which holds every library and love.
  def installdir
    File.join(@root, "installdir")
  end

  # The love executable #love builds.
  def executable
    File.join(@root, LOVE)
  end

  # The build's log.
  def log
    File.join(@root, "build.log")
  end

  # The files the Makefile's download rules make, relative to where they
  # run, each the first part of one: a directory a clone makes, or an
  # archive or installer.
  def downloads
    values = variables(*DOWNLOADS.keys)
    DOWNLOADS.map { |name, rule| rule.include?("%s") ? format(rule, values.fetch(name)) : rule }
  end

  # Downloads what the Makefile builds from into +sources+, unless it is
  # there for this Makefile.
  def fetch
    stamp = File.join(@sources, "stamp")
    if File.exist?(stamp) && File.read(stamp) == fetch_stamp
      say "✅ LÖVE's Linux dependencies are downloaded: #{@sources}"
      return
    end

    FileUtils.rm_rf(@sources)
    FileUtils.mkdir_p(@sources)
    attempt { make(@sources, File.join(@sources, "fetch.log"), *downloads) }
    File.write(stamp, fetch_stamp)
    say "✅ Downloaded LÖVE's Linux dependencies: #{@sources}"
  end

  # The stamp #dependencies writes, whose time is when they were built.
  def dependencies_stamp
    stamp_file("dependencies")
  end

  # Builds every library love links into installdir, from what #fetch
  # downloaded, unless it is current. Raises Failure if a step fails, or
  # if #fetch has not run.
  def dependencies
    if current?("dependencies")
      say "✅ LÖVE's Linux dependencies are current: #{installdir}"
      return installdir
    end

    FileUtils.rm_rf(@root)
    FileUtils.mkdir_p(@root)
    copy_downloads
    make(@root, log, *LIBRARIES)
    File.write(stamp_file("dependencies"), stamp)
    say "✅ Built LÖVE's Linux dependencies: #{installdir}"
    installdir
  end

  # Builds love from the commit the git checkout +love+ is at, against
  # the dependencies, unless it is current, and returns its executable.
  #
  # The gate's two parity lanes each ask for it at the same moment
  # (tasks/gate.rake), and when the dependencies came from a cache
  # without it, each would run the Makefile's configure of love in the
  # same build folder, and one fails ("CMAKE_C_COMPILER not set, after
  # EnableLanguage"). So a build holds a lock beside +root+, which the
  # other waits for, and then finds love current, as ReferenceLove#build
  # does on macOS.
  def love(love)
    FileUtils.mkdir_p(File.dirname(@root))
    File.open("#{@root}.lock", File::RDWR | File::CREAT, 0o644) do |lock|
      lock.flock(File::LOCK_EX)
      love_alone(love)
    end
  end

  private def love_alone(love)
    dependencies
    commit = git(love, "rev-parse", "HEAD")
    if current?("love", commit)
      say "✅ The reference love is current: #{executable}"
      return executable
    end

    FileUtils.rm_f(executable)
    export(love, File.join(@root, "love2d-#{commit}"))
    make(@root, log, LOVE, "LOVE_BRANCH=#{commit}")
    File.write(stamp_file("love"), stamp(commit))
    say "✅ Built the reference love: #{executable}"
    executable
  end

  # What a step's result depends on: the Makefile, this recipe, the
  # compiler, and anything +more+.
  def stamp(*more)
    [
      "makefile #{Digest::SHA256.file(@makefile).hexdigest}",
      "recipe #{Digest::SHA256.file(__FILE__).hexdigest}",
      "compiler #{capture('cc', '--version').lines.first&.strip}",
      *more,
    ].join("\n")
  end

  # The values of the Makefile's +names+, as it sets them, read through a
  # second makefile with a rule that prints one.
  def variables(*names)
    Dir.mktmpdir("lota-linux-build") do |dir|
      printer = File.join(dir, "print.mk")
      File.write(printer, "lota-print-%:\n\t@echo '$*=$($*)'\n")
      output = capture("make", "--no-print-directory", "-s", "-f", @makefile, "-f", printer,
        *names.map { |name| "lota-print-#{name}" }, chdir: dir)
      output.lines(chomp: true).to_h { |line| line.split("=", 2) }
    end
  end

  # The command that runs the Makefile's +targets+ in +dir+, with
  # OVERRIDES, which it writes there, read after it, and +jobs+ jobs at
  # once rather than as many as nproc counts.
  def make_command(dir, *targets)
    overrides = File.join(dir, "lota-overrides.mk")
    File.write(overrides, OVERRIDES)
    ["make", "-f", @makefile, "-f", overrides, "NUMBER_OF_PROCESSORS=#{@jobs || Jobs.count}", *targets]
  end

  # Runs the block until it does not fail, waiting before each new try as
  # SourceArchive does: the downloads' hosts, such as SourceForge, fail now
  # and then, which LÖVE's CI rides out by running them again (its "Get
  # Dependencies for AppImage" step). A download the Makefile left half
  # made, such as a clone, is made again, since make removes nothing it
  # failed to make, so each attempt starts without what the last one left.
  private def attempt
    tries = 0
    begin
      yield
    rescue Failure
      wait = SourceArchive::BACKOFF[tries] or raise
      tries += 1
      say "Retrying the downloads in #{wait} seconds (#{tries} of #{SourceArchive::BACKOFF.size})"
      @pause.call(wait)
      Dir.children(@sources).each { |name| FileUtils.rm_rf(File.join(@sources, name)) unless name.end_with?(".log") }
      retry
    end
  end

  # What the downloads depend on: the Makefile, and which of its downloads
  # #fetch runs.
  private def fetch_stamp
    "makefile #{Digest::SHA256.file(@makefile).hexdigest}\ndownloads #{downloads.join(' ')}"
  end

  private def stamp_file(step)
    File.join(@root, "#{step}.stamp")
  end

  private def current?(step, *more)
    file = stamp_file(step)
    File.exist?(file) && File.read(file) == stamp(*more)
  end

  # Copies each download #fetch made into +root+, where the Makefile then
  # finds it made and downloads nothing.
  private def copy_downloads
    downloads.map { |download| download.split("/").first }.uniq.each do |name|
      source = File.join(@sources, name)
      raise Failure, "#{source} is missing; run bundle exec rake sources:fetch" unless File.exist?(source)

      FileUtils.cp_r(source, @root, preserve: true)
    end
  end

  # The commit +love+ is at, as files, never its working tree.
  private def export(love, target)
    FileUtils.rm_rf(target)
    FileUtils.mkdir_p(target)
    archive, status = Open3.capture2("git", "-C", love, "archive", "HEAD", binmode: true)
    raise Failure, "git archive failed in #{love}" unless status.success?

    _, error, status = Open3.capture3("tar", "-x", "-C", target, stdin_data: archive, binmode: true)
    raise Failure, "tar failed: #{error}" unless status.success?
  end

  # Runs the Makefile's +targets+ in +dir+, logging to +log+.
  private def make(dir, log, *targets)
    command = make_command(dir, *targets)
    say "Running make #{targets.join(' ')} in #{dir} (log: #{log})"
    File.open(log, "a") do |file|
      file.puts("$ #{command.join(' ')}")
      Open3.popen2e(*command, chdir: dir) do |stdin, output, wait|
        stdin.close
        IO.copy_stream(output, file)
        next if wait.value.success?

        file.flush
        raise Failure, "make #{targets.join(' ')} failed; the end of #{log}:\n#{File.readlines(log).last(40).join}"
      end
    end
  end

  private def git(dir, *)
    capture("git", "-C", dir, *)
  end

  private def capture(*command, chdir: Dir.pwd)
    output, status = Open3.capture2(*command, chdir:)
    raise Failure, "#{command.join(' ')} failed" unless status.success?

    output.strip
  end

  private def say(message)
    (@out || $stdout).puts(message)
  end
end
