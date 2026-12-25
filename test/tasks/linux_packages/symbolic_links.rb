# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Symbolic links for a test to make on any system, since Windows lets few
# users make a real one: it answers what LinuxPackages asks of File, and
# leaves a file with the target's path where each link would be.
class SymbolicLinks
  def initialize = @paths = []

  def symlink?(path) = @paths.include?(path)
  def readlink(path) = File.read(path)

  def symlink(target, path)
    @paths << path
    File.write(path, target)
  end

  def delete(path)
    @paths.delete(path)
    File.delete(path)
  end
end
