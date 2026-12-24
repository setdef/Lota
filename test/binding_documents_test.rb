# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "open3"

# A reader understands a file from that file and the code around it. The
# documents that say how to work on Lota change for reasons of their own, so
# a file that cites one of them for a reason sends its reader elsewhere for
# it, and goes wrong when they change. This reads every tracked file outside
# vendor/ and the fixtures and fails on a citation by name.
class BindingDocumentsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  NAMES = /\b(?:AGENTS|CONTRIBUTING|CLAUDE)\.md\b/

  # A Markdown link to the whole of CONTRIBUTING.md invites the reader to
  # contribute, and gives no reason for anything.
  INVITATION = %r{\[[^\]]*\]\((?:\.\./)*CONTRIBUTING\.md\)}

  # The documents themselves, the two settings files that list them as files,
  # and this test.
  EXEMPT = %w[
    AGENTS.md
    CLAUDE.md
    CONTRIBUTING.md
    REUSE.toml
    .config/rdoculous/config.kdl
    test/binding_documents_test.rb
  ].freeze

  def tracked_files
    out, status = Open3.capture2("git", "ls-files", "-z", chdir: ROOT)
    assert_predicate status, :success?
    out.split("\0")
      .reject { |path| path.start_with?("vendor/", "test/fixtures/") || EXEMPT.include?(path) }
      .select { |path| File.file?(File.join(ROOT, path)) }
  end

  def test_no_file_cites_the_documents_on_how_to_work_on_lota
    citations = tracked_files.flat_map do |path|
      File.binread(File.join(ROOT, path)).lines.each_with_index.filter_map do |line, index|
        "#{path}:#{index + 1}" if line.gsub(INVITATION, "").match?(NAMES)
      end
    end

    assert_empty citations, "these lines cite a document on how to work on Lota; give the reason itself"
  end
end
