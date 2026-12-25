# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "etc"
require "open3"

class LinuxPackages
  # What a Linux computer has of what the packages bring, leaving out what a
  # checkout's Links have added to the environment.
  class Computer
    # What stands for the packages where no dpkg can say which are installed:
    # pkg-config's modules for the headers of tasks/apt/build.txt, since SDL
    # leaves out what it can't find without a word, and the programs.
    MODULES = %w[
      alsa
      dbus-1
      egl
      fcitx
      gbm
      gl
      glesv2
      ibus-1.0
      jack
      libcurl
      libdecor-0
      libdrm
      libffi
      libpipewire-0.3
      libpulse
      libudev
      liburing
      samplerate
      sndio
      wayland-client
      x11
      xcursor
      xext
      xfixes
      xi
      xinerama
      xkbcommon
      xrandr
      xscrnsaver
      xtst
      xxf86vm
    ].freeze
    PROGRAMS = %w[make patch pkg-config Xvfb openbox wmctrl].freeze

    # Runs a command, given as Process.spawn takes one, and answers what it
    # printed and its status.
    RUN = -> (*command) { Open3.capture2e(*command) }

    # Answers the C library's name and version, as glibc gives them.
    LIBC = -> { Etc.confstr(Etc::CS_GNU_LIBC_VERSION) }

    # [added] The folder of programs a checkout's Links add to the PATH.
    # [root] Its file system.
    # [env] The environment.
    # [run] What runs a command, as RUN does.
    # [libc] What answers the C library's version, as LIBC does.
    # [executable] Whether a path is a program's. Windows goes by a file's
    #   extension, so tests pass another.
    def initialize(added:, root: "/", env: ENV, run: RUN, libc: LIBC, executable: File.method(:executable?))
      @root = root
      @path = env.fetch("PATH", "").split(File::PATH_SEPARATOR) - [added]
      @run = run
      @libc = libc
      @executable = executable
    end

    # Whether its C library is glibc +version+ or newer.
    def glibc?(version)
      Gem::Version.new(@libc.call.delete_prefix("glibc ")) >= Gem::Version.new(version)
    end

    # Whether it has the file or folder +path+.
    def file?(path) = File.exist?(File.join(@root, path))

    # Whether the program +name+ is on the PATH.
    def program?(name) = @path.any? { |folder| @executable.call(File.join(folder, name)) }

    # Whether its loader finds the shared library +name+.
    def library?(name)
      @libraries ||= @run.call("/sbin/ldconfig", "-p").first.scan(/^\s+(\S+) \(libc6,x86-64/).flatten
      @libraries.include?(name)
    end

    # What it lacks of the packages: their names, by +list+, the command that
    # prints those dpkg doesn't find, or where there is no dpkg the names of
    # MODULES and PROGRAMS.
    def missing(list)
      return @run.call(*list).first.split if program?("dpkg-query")

      PROGRAMS.reject { |name| program?(name) } + MODULES.reject { |name| module?(name) }
    end

    # What installs +missing+, as #missing answers it, for someone with root:
    # the command where there is a dpkg, or where there is none a sentence,
    # since every other distribution names its packages its own way.
    def advice(missing)
      return "Install what has these, by this Linux's names: #{missing.join(' ')}" unless program?("dpkg-query")

      "sudo apt-get install --assume-yes #{missing.join(' ')}"
    end

    private def module?(name)
      environment = { "PATH" => @path.join(File::PATH_SEPARATOR), "PKG_CONFIG_PATH" => nil }
      program?("pkg-config") && @run.call(environment, "pkg-config", "--exists", name).last.success?
    end
  end
end
