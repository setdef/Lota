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

    # The command that lists the packages dpkg doesn't find.
    LIST = %w[bin/apt-packages missing build].freeze

    # The cache's folder: lota/packages in XDG_CACHE_HOME, or in ~/.cache.
    def self.cache(env, home: Dir.home)
      base = env.fetch("XDG_CACHE_HOME", "")
      File.join(base.start_with?("/") ? base : File.join(home, ".cache"), "lota", "packages")
    end

    # [computer] The Computer.
    # [packages] The LinuxPackages.
    # [links] The checkout's Links.
    # [cpu] The computer's processor.
    # [out] Where it says what it does.
    def initialize(computer:, packages:, links:, cpu: RbConfig::CONFIG["host_cpu"], out: $stdout)
      @computer = computer
      @packages = packages
      @links = links
      @cpu = cpu
      @out = out
    end

    # Points the checkout at the packages it needs. Raises Failure where they
    # are missing and none are pinned for the computer's processor.
    def run
      missing = @computer.missing(LIST)
      return @links.remove if missing.empty?

      advice = @computer.advice(missing)
      unless @cpu == "x86_64"
        raise Failure, "Packages that Lota builds with are missing. Install them, then run bin/setup again:\n  #{advice}"
      end

      @links.make(@packages.unpack)
      @out.puts "This checkout uses the Ubuntu packages in #{@packages.root}, since the computer lacks some. " \
        "To use the computer's instead, install them, then run bin/setup again:\n  #{advice}"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  setup = LinuxPackages::Setup
  links = File.expand_path(setup::LINKS)
  computer = LinuxPackages::Computer.new(added: File.join(links, "bin"))
  packages = LinuxPackages.new(lock: LinuxPackages::LOCK, cache: setup.cache(ENV))
  begin
    setup.new(computer:, packages:, links: LinuxPackages::Links.new(folder: links, computer:)).run
  rescue LinuxPackages::Failure => e
    abort "❌ #{e.message}"
  end
end
