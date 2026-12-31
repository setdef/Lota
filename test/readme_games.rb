# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The games the README shows. A fenced Ruby block whose first line names a file
# (# main.rb) is that file of the game its section shows; a section with a
# main.rb is a game.
module ReadmeGames
  README = File.expand_path("../README.md", __dir__)

  # A game: the heading of its section and its files.
  Game = Data.define(:heading, :files)

  # Each game, in order.
  def self.all
    @all ||= File.read(README).split(/^(?=\#{2,3} )/).filter_map do |section|
      files = section.scan(/^\x60{3}ruby\n# (\w+\.rb)\n(.*?)^\x60{3}$/m).to_h
      Game.new(heading: section[/\A#+ (.*)$/, 1], files:) if files.key?("main.rb")
    end
  end
end
