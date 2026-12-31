# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "optparse"

module Lota
  class Fuser
    # Reads what the fuser's program is given after BUILD, as a CI pipeline
    # or a terminal gives it: the game in one file, the folder to write to,
    # and what the app is to be, in <tt>lota fuse</tt>'s words.
    module CommandLine
      # What the fuser's program takes after BUILD.
      USAGE = <<~USAGE
        Usage: --build GAME.lota [FOLDER] [options]

        Makes GAME.lota into an app in FOLDER (default: GAME.lota's folder),
        with an installer: a .dmg on macOS, a setup program on Windows, and a
        .deb on Linux.

        Options:
          --identifier ID         The reverse-DNS name the system knows the app
                                  by (default: com.example.IDENTITY, a
                                  placeholder: replace it before you ship)
          --app-version VERSION   The app's version (default: 0.0.0)
          --icon PATH             The app's icon files in the game, without
                                  their extension: icons/icon for
                                  icons/icon.icns, icons/icon.ico, and
                                  icons/icon-16.png to -512.png
          --sign IDENTITY         Sign the app: a keychain identity on macOS,
                                  a certificate's thumbprint on Windows
          --sign-command COMMAND  Sign a Windows app with COMMAND, which gets
                                  each file's path in place of %1
          --notarize PROFILE      Have Apple notarize the macOS app --sign
                                  signed, with notarytool's PROFILE
      USAGE

      # The options that take a value, as OptionParser reads them.
      VALUES = [
        "--identifier ID",
        "--app-version VERSION",
        "--icon PATH",
        "--sign IDENTITY",
        "--sign-command COMMAND",
        "--notarize PROFILE",
      ].freeze

      # The archive, the folder to write to, or +nil+ for the archive's own,
      # and the Fuser::Options that +arguments+ give. Raises Fuser::Error,
      # with USAGE, for a line it cannot read.
      #
      # === Example
      #
      #   Lota::Fuser::CommandLine.parse(["Sample Game.lota", "--app-version", "1.0.0"])
      #   # => ["Sample Game.lota", nil, #<data Lota::Fuser::Options app_version="1.0.0", ...>]
      def self.parse(arguments)
        given = {} #: Hash[Symbol, String | bool]
        archive, folder, *more = parser.parse(arguments, into: given)
        refuse("--build needs the game in one file to make an app of.") unless archive
        refuse("takes one game in one file and one folder, but got #{more.join(' ')}") unless more.empty?
        [archive, folder, options(given)]
      rescue OptionParser::ParseError => error
        refuse(error.message)
      end

      # The parser of the options. It takes no abbreviation, so that a
      # mistyped option is never read as another. It takes <tt>--deb</tt>,
      # which Lota 0.9 needed for a <tt>.deb</tt>, for the CI jobs that
      # still give it: it changes nothing, since every Linux app gets one.
      private_class_method def self.parser
        OptionParser.new do |parser|
          parser.require_exact = true
          VALUES.each { |option| parser.on(option) }
          parser.on("--deb")
        end
      end

      # The Fuser::Options for what the parser read, which it names as the
      # command line does.
      private_class_method def self.options(given)
        given.delete(:deb)
        empty, = given.find { |_, value| value == "" }
        refuse("--#{empty} needs a value") if empty
        Fuser.options(**given.transform_keys { |name| name.to_s.tr("-", "_").to_sym })
      end

      private_class_method def self.refuse(message)
        raise Error, "#{message}\n#{USAGE}"
      end
    end
  end
end
