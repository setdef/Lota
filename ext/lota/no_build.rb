# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../../lib/lota/version"

module Lota
  # What Lota's source gem says for a desktop, as its extension's build stops.
  # RubyGems, Bundler, and fledge build take that gem for a platform that Lota
  # has no build for, or that a project's Gemfile.lock lacks. Only a phone's
  # app can be built with it.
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

    # What this gem is for, whichever platform it was taken for.
    PURPOSE = "This gem is for apps on phones."

    # Ends the process, saying why the gem, or the clone, in the folder
    # +root+ can't be built.
    def self.stop(root)
      abort message unless File.exist?(File.join(root, ".git"))

      abort "Lota builds LÖVE's engine from vendor/love. Run git submodule update --init in #{root}."
    end

    # What a person reads when this gem was taken for +local+, a
    # Gem::Platform. While fledge build --target compiles, RubyGems gives the
    # app's platform there and not the computer's, and nothing is installed, so
    # the text says neither "this computer" nor "installed".
    def self.message(local = Gem::Platform.local)
      name = platform(local)
      BUILDS.key?(name) ? unlocked(name) : unbuilt(name)
    end

    # For the platform +name+, whose build Bundler would have taken had the
    # project locked it. Bundler can lock +ruby+ and the platform of the
    # computer it runs on alone, so this is what a second system meets.
    def self.unlocked(name)
      <<~MESSAGE
        Lota #{VERSION} has a build for #{name} (#{BUILDS.fetch(name)}, or later), but this gem isn't it. #{PURPOSE}

        Your project's Gemfile.lock lacks that build. In the project, run:

            bundle lock --add-platform #{name}

        Then run the command that stopped again. If you have Fledge and no Bundler, run fledge bundle in place of bundle.
      MESSAGE
    end

    # For the platform +name+, which Lota has no build for.
    def self.unbuilt(name)
      <<~MESSAGE
        Lota #{VERSION} has no build for #{name}. It has builds for these, on the system named or a later one:

        #{BUILDS.map { |build, system| "    #{build.ljust(20)}#{system}" }.join("\n")}

        #{PURPOSE}
      MESSAGE
    end
    private_class_method :unlocked, :unbuilt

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
