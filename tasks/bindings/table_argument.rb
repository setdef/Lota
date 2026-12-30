# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "analysis"
require_relative "calls"
require_relative "statements"

module Bindings
  # The form of a wrap function that reads a list from a table, with its
  # reads of the table made reads of a Ruby Array.
  #
  # LÖVE takes a list as a table or as every argument that is left, and has
  # a loop for each (w_isDown, wrap_Keyboard.cpp:46-87). Ruby passes an Array
  # either way, so a binding needs the table's loop alone. The loop pushes an
  # element with lua_rawgeti, reads it at a position that counts back from
  # the top of the stack, and pops it. TableArgument follows those pushes,
  # and puts in place of each read one of the element it finds there.
  class TableArgument
    # What a port calls the Array.
    NAME = "values"
    # A variable that says whether the argument is a table.
    FLAG = /\Abool\s+(?<name>\w+)\s*=\s*(?<test>lua_istable\s*\(\s*L\s*,\s*\d+\s*\))\z/
    # What Ruby passes for an element of each kind a loop reads.
    ELEMENTS = { number: "number_or_text", integer: "number_or_text", string: "text_or_number" }.freeze
    # A variable that holds an element's text.
    TEXT = /\Aconst\s+char\s*\*\s*(?<name>\w+)\s*=\s*luaL_checkstring\s*\(\s*L\s*,\s*-/
    READ = /(?:\(\s*(?<cast>\w+)\s*\)\s*)?\b(?<reader>\w+)\s*(?:<\s*[\w:]+\s*>\s*)?\(\s*L\s*,\s*-(?<depth>\d+)\s*\)/
    # An element of a std::vector that a loop sets by its index.
    SET = /\A(?<vector>\w+)\s*\[\s*(?<index>\w+)\s*\](?=\s*=(?!=))/

    # [index] The table's position on the Lua stack.
    # [helpers] LÖVE's luax_check* helpers, to the classes they check for
    #   (Catalog#helpers).
    def initialize(index, helpers)
      @index = index
      @helpers = helpers
      @elements = []
      @texts = {}
    end

    # The RBS of the Array.
    def rbs
      "Array[#{@elements.uniq.join(' | ')}]"
    end

    # +nodes+ with each flag that says whether the argument is a table
    # replaced by the test it holds, so that the test picks its form.
    def self.without_flags(nodes)
      flags = nodes.filter_map { |node| node.text.match(FLAG) }.to_h { |match| [match[:name], match[:test]] }
      nodes.reject { |node| node.text.match?(FLAG) }.map { |node| node.map_text { |text| Statements.rename(text, flags) } }
    end

    # The +nodes+ of the table's form, with what they read from the table
    # read from the Array.
    def statements(nodes)
      pushed = []
      nodes = nodes.flat_map { |node| (node.kind == :block) ? node.body : [node] }
      counted(nodes).filter_map { |node| statement(node, pushed) }
    end

    # +nodes+, with the variable that LÖVE declares as the count of the
    # arguments and then sets to the table's length, as w_newPolygonBody's
    # argc is (wrap_Physics.cpp:144-148), declared as that length.
    private def counted(nodes)
      name = nodes.filter_map { |node| node.text[/\Aint\s+(\w+)\s*=\s*lua_gettop\b/, 1] }.first or return nodes
      nodes.reject { |node| node.text.match?(/\Aint\s+#{name}\b/) }
        .map { |node| node.text.match?(/\A#{name}\s*=(?!=)/) ? node.with(text: "int #{node.text}") : node }
    end

    private def statement(node, pushed)
      return node.with(kind: :each, text: length(node.text), body: statements(node.body)) if node.kind == :loop

      text = length(node.text)
      if (element = text[/\Alua_rawgeti\s*\(\s*L\s*,\s*#{@index}\s*,\s*(.+)\)\z/m, 1])
        # clang-tidy's readability-math-missing-parentheses asks for the
        # brackets.
        pushed << element.sub(/\w+ \* \w+\z/) { |product| "(#{product})" }
        return
      end
      return if text.match?(/\Alua_pop\s*\(/)

      node.with(text: read(text, pushed), body: statements(node.body), alternative: statements(node.alternative))
    end

    # +text+ with the table's length, an int as every wrap function casts it,
    # made the Array's.
    private def length(text)
      text.gsub(/\(int\)\s*luax_objlen\s*\(\s*L\s*,\s*#{@index}\s*\)/, "static_cast<int>(ruby::length(#{NAME}))")
    end

    # +text+ with each read from the top of the stack made a read of the
    # element pushed there. Text is held in a std::string, since the read
    # makes one.
    private def read(text, pushed)
      text = Statements.rename(text, @texts)
      text = text.sub(TEXT) do |start|
        name = Regexp.last_match(:name)
        @texts[name] = "#{name}.c_str()"
        start.sub(/const\s+char\s*\*\s*/, "const std::string ")
      end
      text = text.sub(SET, '\k<vector>.at(\k<index>)')
      text.gsub(READ) do
        match = Regexp.last_match
        value(match[:reader], match[:cast], "ruby::element(#{NAME}, #{pushed.fetch(-match[:depth].to_i)})", match[0])
      end
    end

    private def value(reader, cast, element, call)
      type = Calls.in(call).first.template || @helpers[reader]
      kind = Analysis::READERS.fetch(reader, :object)
      @elements << ELEMENTS.fetch(kind) { type }
      case kind
      when :string then "ruby::read<TextOrNumber>(#{element})"
      when :integer then "ruby::read<NumberOrText<#{cast || 'long long'}>>(#{element})"
      when :number then "static_cast<#{cast || 'double'}>(ruby::read<NumberOrText<double>>(#{element}))"
      else "ruby::read<#{type} *>(#{element})"
      end
    end
  end
end
