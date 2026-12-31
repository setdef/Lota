# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"

# The checkout of a game's repository, the only folder that the iOS kit
# takes files of the game's from. Its links are the developer's, and in
# CI one that leads out of it reaches the runner's own files.
class KitRepository
  # What copy raises for a link that the kit can't follow. The message says
  # which link and what to do about it.
  class BadLink < StandardError
  end

  attr_reader :root

  # +root+ is the checkout's real path.
  def initialize(root)
    @root = root
  end

  # Whether +path+, with its links followed, is the checkout or in it.
  def holds?(path)
    within?(File.realpath(path), @root)
  end

  # Whether +path+ is written as a path in the checkout, and a link takes it
  # somewhere else.
  def leads_out?(path)
    File.exist?(path) && within?(File.expand_path(path), @root) && !holds?(path)
  end

  # What is wrong with the link at +path+, which leads_out?.
  def leading_out(path)
    "#{name(path)} is a link that leads out of the game's repository"
  end

  # What the developer reads as the link at +path+, which leads_out?, stops
  # the kit.
  def refusal_to_follow(path)
    "#{leading_out(path)}, so the kit can't take what it leads to; put the file or folder itself in its place, or remove the link"
  end

  # Copies the folder +from+ to +to+ with each link as what it leads to,
  # since that is what the game finds there, leaving out the paths in +skip+,
  # the folders in +left_out+ whichever way the game reaches them, and links
  # that lead nowhere. Raises BadLink for a link that leads out of the
  # checkout, or to a folder that the copy is already inside.
  def copy(from, to, skip:, left_out:, inside: [])
    inside += [File.realpath(from)]
    FileUtils.mkdir_p(to)
    Dir.each_child(from) do |child|
      source = File.join(from, child)
      next if skip.include?(source) || !File.exist?(source)

      real = File.realpath(source)
      next if left_out.any? { |folder| within?(real, folder) }

      check(source, real, inside)
      target = File.join(to, child)
      if File.directory?(real)
        copy(source, target, skip:, left_out:, inside:)
      else
        FileUtils.cp(source, target, preserve: true)
      end
    end
  end

  private def check(source, real, inside)
    raise BadLink, refusal_to_follow(source) unless within?(real, @root)
    return unless File.symlink?(source) && inside.any? { |folder| within?(folder, real) }

    raise BadLink, "#{name(source)} is a link to a folder that it is in, so a copy of the game would never end; " \
      "remove the link"
  end

  private def within?(path, folder)
    File.join(path, "").start_with?(File.join(folder, ""))
  end

  private def name(path)
    path.delete_prefix(File.join(@root, ""))
  end
end
