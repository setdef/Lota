# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Fuse
    # The Git of the computer that builds an app, which Fledge asks what a
    # project ignores, and with which Bundler and Fledge fetch a gem from Git.
    class Git
      # The Git of a computer whose RubyGems platform is +platform+.
      def initialize(platform)
        @platform = platform
      end

      # Whether Git runs here. A Mac without Apple's command line tools has a
      # <tt>/usr/bin/git</tt> that only offers to install them, and
      # xcode-select tells whether they are there without the offer.
      def there?
        path = program
        return false unless path
        return true unless path == "/usr/bin/git" && @platform.include?("darwin")

        system("/usr/bin/xcode-select", "--print-path", out: File::NULL, err: File::NULL) ? true : false
      end

      # The path of Git's program on PATH, with Windows' extensions for a
      # program, or +nil+.
      private def program(windows: Gem.win_platform?)
        extensions = windows ? ENV.fetch("PATHEXT", ".EXE;.BAT;.CMD").split(";") : [""]
        ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |folder|
          extensions.each do |extension|
            candidate = File.join(folder, "git#{extension}")
            return candidate if File.file?(candidate) && File.executable?(candidate)
          end
        end
        nil
      end
    end
  end
end
