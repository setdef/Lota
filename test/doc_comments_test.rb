# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"

# The doc comments on the signatures, which are Markdown.
class DocCommentsTest < Minitest::Test
  # A line of a definition list's description, a blank one, and a line
  # indented by four spaces, which Markdown takes for code.
  CUT_DESCRIPTION = /^\s*# :   .*\n\s*#\n\s*#     .*/

  def test_no_description_in_a_list_goes_on_as_code
    cut = Dir[File.join(File.expand_path("..", __dir__), "sig/**/*.rbs")].flat_map do |path|
      File.read(path).scan(CUT_DESCRIPTION).map { |found| "#{path}:\n#{found}" }
    end

    assert_empty cut, "indent the lines of a description by four spaces, with no blank line among them (documentation_style.md)"
  end
end
