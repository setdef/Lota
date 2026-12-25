# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig"
require_relative "../linux_packages"
require_relative "computer"
require_relative "links"

class LinuxPackages
  # What bin/setup and the pre-push hook run on Linux before anything
  # compiles: a checkout uses the packages the computer has installed, or
  # where some are missing, the ones LinuxPackages unpacks. It runs before
  # the bundle is there, so it needs only Ruby.
  class Setup
    # The folder of a checkout's Links, which mise.toml lists.
    LINKS = "vendor/packages"

    # Ubuntu 22.04's glibc, which the unpacked libraries need. With an older
    # one, a check that links one of them fails, and SDL builds without it.
    GLIBC = "2.35"

    # The command that lists the packages dpkg doesn't find.
    LIST = %w[bin/apt-packages missing build].freeze

    # The cache's folder: lota/packages in XDG_CACHE_HOME, or in ~/.cache.
    def self.cache(env, home: Dir.home)
      base = env.fetch("XDG_CACHE_HOME", "")
      File.join(base.start_with?("/") ? base : File.join(home, ".cache"), "lota", "packages")
    end

    # Sets up the checkout at +checkout+, for a program with +env+, and ends
    # it with what went wrong when the packages can't be had.
    def self.start(checkout: Dir.pwd, env: ENV, computer: Computer.new(added: File.join(checkout, LINKS, "bin"), env:),
      cpu: RbConfig::CONFIG["host_cpu"]
    )
      $stdout.sync = true
      packages = LinuxPackages.new(lock: File.join(checkout, LOCK), cache: cache(env))
      new(computer:, packages:, links: Links.new(folder: File.join(checkout, LINKS), computer:), cpu:).run
    rescue Failure => e
      abort "❌ #{e.message}"
    end

    # [computer] The Computer.
    # [packages] The LinuxPackages.
    # [links] The checkout's Links.
    # [cpu] The computer's processor.
    # [out] Where it says what it does.
    def initialize(computer:, packages:, links:, cpu:, out: $stdout)
      @computer = computer
      @packages = packages
      @links = links
      @cpu = cpu
      @out = out
    end

    # Points the checkout at the packages it needs. Raises Failure where they
    # are missing and the pinned ones don't run on the computer.
    def run
      missing = @computer.missing(LIST)
      return @links.remove if missing.empty?

      advice = @computer.advice(missing)
      unless @cpu == "x86_64" && @computer.glibc?(GLIBC)
        raise Failure, "Packages that Lota builds with are missing, and bin/setup has copies only for x86_64 " \
          "with glibc #{GLIBC} or newer. Install them, then run bin/setup again:\n  #{advice}"
      end

      @links.make(@packages.unpack)
      @out.puts "This checkout uses the Ubuntu packages in #{@packages.root}, since the computer lacks some. " \
        "To use the computer's instead, install them, then run bin/setup again:\n  #{advice}"
    end
  end
end
