# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Fuse
    # How Fledge signs the app: what its <tt>--sign</tt>,
    # <tt>--sign-command</tt>, and <tt>--notarize</tt> are given.
    class Signing < ::Data.define(:sign, :sign_command, :notarize)
      # The signing +options+ ask for, which hold a sign, a sign_command,
      # and a notarize.
      def self.of(options)
        new(sign: options.sign, sign_command: options.sign_command, notarize: options.notarize)
      end

      # Raises Error for the signing options Fledge refuses together, with
      # the words Fledge refuses them with (its
      # lib/fledge/cli/build/options.rb, Options.check, at FLEDGE_REF), so
      # that the build stops before it takes minutes, not after.
      def check
        raise Error, "--sign and --sign-command each sign the app; give one of them" if sign && sign_command
        return unless notarize && !sign

        raise Error, "--notarize needs --sign IDENTITY, the Developer ID Application identity Apple notarizes"
      end

      # The arguments <tt>fledge build</tt> takes for these options.
      def arguments
        { "--sign" => sign, "--sign-command" => sign_command, "--notarize" => notarize }.filter_map do |option, value|
          [option, value] if value
        end.flatten
      end
    end
  end
end
