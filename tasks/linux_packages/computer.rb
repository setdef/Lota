# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"

class LinuxPackages
  # What a Linux computer has of what the packages bring, leaving out what a
  # checkout's Links have added to the environment.
  class Computer
    # What stands for the packages where no dpkg can say which are installed:
    # modules SDL and fiddle don't build without, and the programs the tests
    # open windows with.
    MODULES = %w[x11 xext xcursor xi xfixes xrandr xss wayland-client xkbcommon egl libffi].freeze
    PROGRAMS = %w[make pkg-config Xvfb openbox].freeze

    # [root] Its file system.
    # [env] The environment.
    # [added] The folder of programs a checkout's Links add to the PATH.
    # [ldconfig] The program that lists what the loader finds.
    def initialize(added:, root: "/", env: ENV, ldconfig: "/sbin/ldconfig")
      @added = added
      @root = root
      @path = env.fetch("PATH", "").split(File::PATH_SEPARATOR) - [added]
      @ldconfig = ldconfig
    end

    # Whether it has the file or folder +path+.
    def file?(path) = File.exist?(File.join(@root, path))

    # Whether the program +name+ is on the PATH.
    def program?(name) = @path.any? { |folder| File.executable?(File.join(folder, name)) }

    # Whether its loader finds the shared library +name+.
    def library?(name)
      @libraries ||= Open3.capture2(@ldconfig, "-p").first.scan(/^\s+(\S+) \(libc6,x86-64/).flatten
      @libraries.include?(name)
    end

    # What it lacks of the packages: their names, by +list+, the command that
    # prints those dpkg doesn't find, or where there is no dpkg the names of
    # MODULES and PROGRAMS.
    def missing(list)
      return Open3.capture2(*list).first.split if program?("dpkg-query")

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
      program?("pkg-config") && system(environment, "pkg-config", "--exists", name)
    end
  end
end
