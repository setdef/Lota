# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "prism"

# Whether a test file starts Minitest by itself. One that doesn't runs no
# test when Ruby runs it alone, as CI's Windows checks do, and passes
# unnoticed where another file in the same process starts Minitest, as in
# rake test:at_once.
#
# It is read from the file's text, since running each file alone would
# load the engine once for each.
module TestStart
  # What starts Minitest as Ruby exits.
  AUTORUN = "minitest/autorun"

  # Whether the file at +path+, or a file it requires, requires AUTORUN,
  # outside any condition, method, or block. +folder+ is on the load path.
  def self.starts?(path, folder: "test", seen: [])
    return false if seen.include?(path)

    seen << path
    requires(path).any? do |method, name|
      next true if name == AUTORUN

      file = File.join((method == :require_relative) ? File.dirname(path) : folder, "#{name.delete_suffix('.rb')}.rb")
      File.file?(file) && starts?(file, folder:, seen:)
    end
  end

  # The method and the name of each require or require_relative that the
  # file at +path+ always runs.
  private_class_method def self.requires(path)
    calls = Prism.parse_file(path).value.statements.body.grep(Prism::CallNode)
    calls.select { |call| %i[require require_relative].include?(call.name) }.filter_map do |call|
      name = call.arguments&.arguments&.first
      [call.name, name.unescaped] if name.is_a?(Prism::StringNode)
    end
  end
end
