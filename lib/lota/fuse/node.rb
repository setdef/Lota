# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Fuse
    # A node of <tt>fledge.kdl</tt>, the KDL 2 document (https://kdl.dev)
    # Fledge reads a project's settings from: a name, then its values, its
    # properties, and, in braces, its children.
    #
    # Fuse writes a few nodes and reads none, so this class writes the part
    # of KDL those need, rather than have every game depend on a gem that
    # also parses it. Every String is quoted, so a value never reads as a
    # number, a keyword, or a node.
    #
    # === Example
    #
    #   association = Lota::Fuse::Node.build("file-association", "Lota game", properties: { "defines-type" => true },
    #     children: [Lota::Fuse::Node.build("extensions", "lota")])
    #   puts association
    #   # file-association "Lota game" defines-type=#true {
    #   #     extensions "lota"
    #   # }
    class Node < ::Data.define(:name, :values, :properties, :children)
      # The characters of a quoted string that KDL reads as something else:
      # its quote, its escape, and the control characters, line ends among
      # them.
      ESCAPED = /["\\\p{Cntrl}\u2028\u2029]/

      # What each level of children is indented by.
      INDENT = "    "

      # The node +name+ with +values+, each a String, +true+, or +false+.
      def self.build(name, *values, properties: {}, children: [])
        new(name:, values:, properties:, children:)
      end

      # The document that holds +nodes+, under the comment +heading+.
      def self.document(heading, nodes)
        "// #{heading}\n#{nodes.map { |node| "#{node}\n" }.join}"
      end

      # The node as KDL writes it, with no line end after it.
      def to_s
        words = [name, *values.map { |value| literal(value) }, *properties.map { |key, value| "#{key}=#{literal(value)}" }]
        return words.join(" ") if children.empty?

        "#{words.join(' ')} {\n#{children.join("\n").gsub(/^/, INDENT)}\n}"
      end

      private def literal(value)
        return "##{value}" unless value.is_a?(String)

        quoted = value.gsub(ESCAPED) { |character| %w[" \\].include?(character) ? "\\#{character}" : "\\u{#{character.ord.to_s(16)}}" }
        %("#{quoted}")
      end
    end
  end
end
