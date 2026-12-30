# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../../lib/lota/version"

module Lota
  # What the install of Lota's source gem says on a desktop, as it stops.
  # RubyGems and Bundler take that gem on a computer that Lota has no build
  # for, and Fledge takes it for a phone's app.
  module NoBuild
    # The computers that Lota has a build for, by RubyGems' platform, and the
    # oldest system each needs.
    BUILDS = {
      "arm64-darwin" => "macOS 26 on Apple silicon",
      "x86_64-linux-gnu" => "Linux with glibc 2.35, such as Ubuntu 22.04 and Debian 12",
      "aarch64-linux-gnu" => "Linux with glibc 2.39, such as Ubuntu 24.04 and Debian 13",
      "x64-mingw-ucrt" => "Windows 11 on x64",
      "aarch64-mingw-ucrt" => "Windows 11 on ARM64",
    }.freeze

    # Ends the process, saying why the gem, or the clone, in the folder
    # +root+ can't be built.
    def self.stop(root)
      abort message unless File.exist?(File.join(root, ".git"))

      abort "Lota builds LÖVE's engine from vendor/love. Run git submodule update --init in #{root}."
    end

    # What a person reads whose computer is of +local+, a Gem::Platform.
    def self.message(local = Gem::Platform.local)
      name = platform(local)
      <<~MESSAGE
        Lota #{VERSION} wasn't installed. This gem is for apps on phones, and for computers that Lota has no build for.

        This computer's platform is #{name}. Lota has builds for these, on the system named or a later one:

        #{BUILDS.map { |build, system| "    #{build.ljust(20)}#{system}" }.join("\n")}

        If #{name} is one of them, your project's Gemfile.lock lacks it. In the project, run:

            bundle lock --add-platform #{name}
            bundle install
      MESSAGE
    end

    # The name of the platform +local+ as Lota's gems have it: without the
    # version of macOS, and with the gnu that RubyGems leaves out.
    #
    # === Example
    #
    #   Lota::NoBuild.platform(Gem::Platform.new("x86_64-linux")) # => "x86_64-linux-gnu"
    def self.platform(local)
      return "#{local.cpu}-darwin" if local.os == "darwin"

      (local.os == "linux" && !local.version) ? "#{local}-gnu" : local.to_s
    end
  end
end
