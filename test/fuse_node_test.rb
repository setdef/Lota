# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/fuse"

module Lota
  # The part of KDL 2 that Lota's tools write fledge.kdl in.
  class FuseNodeTest < Minitest::Test
    Node = Fuse::Node

    def test_a_node_is_its_name_and_its_values_in_order
      assert_equal "installers", Node.build("installers").to_s
      assert_equal 'ship-ignored "game/Pong" "NOTICES.txt"', Node.build("ship-ignored", "game/Pong", "NOTICES.txt").to_s
      assert_equal "build-tools #true", Node.build("build-tools", true).to_s
      assert_equal "build-tools #false", Node.build("build-tools", false).to_s
    end

    def test_a_string_that_kdl_reads_as_another_value_is_quoted
      assert_equal 'version "1.10"', Node.build("version", "1.10").to_s
      assert_equal 'name "#true"', Node.build("name", "#true").to_s
      assert_equal 'name ""', Node.build("name", "").to_s
    end

    def test_what_would_end_a_string_or_its_line_is_escaped
      assert_equal 'name "Say \"hi\" \\\\o/"', Node.build("name", 'Say "hi" \o/').to_s
      assert_equal 'name "two\u{a}lines\u{2028}and\u{0}more"', Node.build("name", "two\nlines\u2028and\0more").to_s
      assert_equal 'name "日本語 🎮"', Node.build("name", "日本語 🎮").to_s
    end

    def test_properties_and_children_follow_the_values
      folder = Node.build("file-association", "Folder", properties: { "folders" => true })
      game = Node.build("file-association", "Lota game", properties: { "defines-type" => true, "role" => "viewer" },
        children: [Node.build("extensions", "lota"), Node.build("outer", children: [Node.build("inner")])])

      assert_equal 'file-association "Folder" folders=#true', folder.to_s
      assert_equal <<~KDL.chomp, game.to_s
        file-association "Lota game" defines-type=#true role="viewer" {
            extensions "lota"
            outer {
                inner
            }
        }
      KDL
    end

    def test_a_document_is_a_comment_and_a_node_to_a_line
      assert_equal %(// Written by a test.\nname "Pong"\nkind "windowed"\n),
        Node.document("Written by a test.", [Node.build("name", "Pong"), Node.build("kind", "windowed")])
    end
  end
end
