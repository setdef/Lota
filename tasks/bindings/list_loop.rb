# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "calls"
require_relative "statements"

module Bindings
  # A wrap function that returns a list, read for the loop that makes it.
  #
  # LÖVE returns a list from the engine in one of two ways, a table it
  # fills in a loop (w_getActiveEffects, wrap_Audio.cpp:489-503) or a value
  # for each element (w_Joystick_getAxes, wrap_Joystick.cpp:106-115), and
  # counts the elements in either an index or none. A binding returns an
  # Array of them for both, so ListLoop has one shape for all of these: a
  # statement that makes the Array, with room for as many as LÖVE counts,
  # and a loop whose pushes each add a value to it.
  #
  # A loop over a vector's indexes becomes one over its elements, as
  # clang-tidy's modernize-loop-convert asks.
  class ListLoop
    # What an index loop's body calls the element it reads.
    ELEMENT = "element"
    INDEXES = /\A(?:int|size_t|unsigned int)\s+(?<index>\w+)\s*=\s*0\s*;\s*\k<index>\s*<\s*(?:\(int\)\s*)?(?<count>.+?)\s*;\s*(?:\+\+\s*\k<index>|\k<index>\s*\+\+)\z/
    ELEMENTS = /\A(?:const\s+)?[\w:]+\s*&?\s*(?<name>\w+)\s*:\s*(?<list>\w+)\z/
    # LÖVE's name for the element, where it gives it one.
    NAMES = /\Aconst\s+[\w:]+\s*&\s*(?<name>\w+)\s*=\s*#{ELEMENT}\z/
    # What makes the table, and what puts a value pushed in it: with
    # lua_rawseti, which has the index, or with lua_rawset, for which LÖVE
    # pushes the index first.
    CREATES = /\Alua_createtable\s*\(\s*L\s*,(?<array>.+),(?<hash>[^,]+)\)\z/m
    STORES = /\Alua_rawset(?:i)?\s*\(\s*L\s*,/
    # A count of the elements, as a wrap function returns it.
    COUNT = /\A\(int\)\s*(?<list>\w+)\.size\(\)\z/

    # The types of the variables that hold an element, by name.
    attr_reader :elements

    # [nodes] The statements of the bound form.
    # [analysis] Its Analysis.
    def initialize(nodes, analysis)
      @nodes = nodes
      @analysis = analysis
      @elements = {}
    end

    # Whether the form returns a list this reads.
    def list?
      !loop_node.nil? && (table? || @nodes.last.text.match?(COUNT))
    end

    # The statements, with a :list node that makes the Array, whose text is
    # how many values it has room for, and an :each node for the loop.
    def statements
      before, after = @nodes.partition.with_index { |_, position| position < @nodes.index(loop_node) }
      counters = before.map { |node| node.text[/\Aint\s+(\w+)\s*=\s*1\z/, 1] }.compact
      before = before.reject { |node| node.text.match?(CREATES) || counters.include?(node.text[/\Aint\s+(\w+)/, 1]) }
      [*before, list, each, after.last.with(text: "results")]
    end

    private def loop_node
      loops = @nodes.select { |node| node.kind == :loop }
      loops.first if loops.one? && @nodes[-2].equal?(loops.first) && @nodes.last.kind == :return && loops.first.text.match?(Regexp.union(INDEXES, ELEMENTS))
    end

    private def table?
      @nodes.last.text == "1" && @nodes.any? { |node| node.text.match?(CREATES) }
    end

    # LÖVE gives lua_createtable the count as room for the table's array or
    # for its hash, and 0 for the other.
    private def list
      created = @nodes.filter_map { |node| node.text.match(CREATES) }.first
      count = created ? created.values_at(:array, :hash).map(&:strip).find { |room| room != "0" } : @nodes.last.text
      count = count.sub(/\A\(int\)\s*/, "")
      @nodes.last.with(kind: :list, text: count.include?(".size()") ? count : "static_cast<std::size_t>(#{count})")
    end

    private def each
      node = loop_node
      if (match = node.text.match(ELEMENTS))
        return node.with(kind: :each, text: header(match[:name], match[:list]), body: values(node.body))
      end

      match = node.text.match(INDEXES)
      list = match[:count][/\A(\w+)\.size\(\)\z/, 1]
      return node.with(kind: :each, text: node.text, body: values(node.body)) unless list

      element = /\b#{list}\s*\[\s*#{match[:index]}\s*\]/
      body = values(node.body, element)
      name = body.first.text[NAMES, :name]
      node.with(kind: :each, text: header(name || ELEMENT, list), body: name ? body.drop(1) : body)
    end

    # The loop's declaration of +name+, an element of +list+, as clang-tidy
    # asks for each kind: a pointer says that it's one, and anything but a
    # number is taken by reference.
    private def header(name, list)
      declared = @nodes.filter_map { |node| node.text[/\A(std::vector.+>)\s*#{list}\s*=/m, 1] }.first || @analysis.declared_type(list)
      type = (declared.to_s[/\A(?:const\s+)?std::vector\s*<\s*(.+?)\s*>\s*&?\z/m, 1] || @analysis.type_of(name)).to_s
      @elements[name] = type
      declared = if type.end_with?("*") then "auto *const "
      elsif %w[float double int].include?(type) then "const #{type} "
      else "const auto &"
      end
      "#{declared}#{name} : #{list}"
    end

    # The statements of the loop's body that push a value, and those that
    # work one out, with +element+, a subscript, read as the element.
    private def values(nodes, element = nil)
      nodes = nodes.flat_map { |node| (node.kind == :block) ? node.body : [node] }
      kept = nodes.each_with_index.reject do |node, position|
        node.text.match?(STORES) || (node.text.match?(/\Alua_push(?:number|integer)\b/) && !stored?(nodes, position))
      end
      kept.map { |node, _| element ? node.map_text { |text| text.gsub(element, ELEMENT) } : node }
    end

    # Whether the value pushed at +position+ is one the list holds, and not
    # the index lua_rawset takes from beneath the value pushed after it.
    private def stored?(nodes, position)
      nodes[position + 2]&.text.to_s !~ /\Alua_rawset\s*\(/
    end
  end
end
