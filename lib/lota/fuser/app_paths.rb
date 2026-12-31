# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../archive"

module Lota
  class Fuser
    # The paths of an app's files on Windows. makensis, which writes the
    # setup program, opens none longer than MAX_PATH less its null, even
    # where long paths are enabled, and Fledge then writes no app.
    module AppPaths
      # Raises Fuser::Error when the app in +folder+ would have a file at too
      # long a path, saying what to do with +archive+, the game's file name.
      # +trees+ maps each folder of the app to the folder that has its files.
      def self.check(folder, trees, archive:)
        longest = longest(folder, trees)
        excess = longest - Archive::FILE_PATH_LIMIT
        return unless excess.positive?

        raise Error, "the path is too long for Windows. In #{File.dirname(folder).tr('/', '\\')}, the app's longest file " \
          "would be at a path of #{longest} characters, and the setup program can't have one longer than " \
          "#{Archive::FILE_PATH_LIMIT}. Move #{archive} to a folder with a path at least #{excess} " \
          "#{(excess == 1) ? 'character' : 'characters'} shorter, such as C:\\Games, and make the app again. With #{BUILD}, you can name that folder after the .lota."
      end

      # The length of the longest path of a file in +trees+ once it is in
      # +folder+, in UTF-16 code units, as Windows counts.
      private_class_method def self.longest(folder, trees)
        paths = trees.flat_map do |name, tree|
          Dir.glob("**/*", File::FNM_DOTMATCH, base: tree).select { |path| File.file?(File.join(tree, path)) }
            .map { |path| "#{folder}/#{name}/#{path}" }
        end
        paths.map { |path| path.encode(Encoding::UTF_16LE).bytesize / 2 }.max.to_i
      end
    end
  end
end
