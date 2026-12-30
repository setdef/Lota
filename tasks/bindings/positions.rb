# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "statements"

module Bindings
  # The stack positions that a wrap function works out, as the bound form has
  # them.
  #
  # Where an argument may be left out in the middle, LÖVE keeps the position of
  # the ones after it in a variable, such as w_arc's startidx, which is 3 after
  # an arc mode and 2 without one (wrap_Graphics.cpp:3726-3760). The bound form
  # either has the argument or doesn't, so each of its positions is one number,
  # which Positions follows from statement to statement.
  class Positions
    # A variable that a read or a test of the stack uses.
    USE = /\b(?!luax?_push)\w+(?:<[\w:]+>)?\(\s*L\s*,\s*(?:\d+\s*\+\s*)?(?<name>[a-z]\w*)\b/
    SET = /\A(?:int\s+)?(?<name>\w+)\s*=\s*(?<left>\d+)(?:\s*\+\s*(?<right>\d+))?\z/
    SUM = /(?<=\(L,)\s*(?<left>\d+)\s*\+\s*(?<right>\d+)\b/
    # A variable that holds how many arguments there are.
    COUNT = /\Aint\s+(?<name>\w+)\s*=\s*lua_gettop\s*\(\s*L\s*\)/

    # +nodes+ without each count of the arguments that nothing uses once the
    # form is picked, as w_newCircleShape's top is (wrap_Physics.cpp:312).
    def self.without_counts(nodes)
      nodes.reject do |node|
        name = node.text[COUNT, :name]
        name && (nodes - [node]).none? { |other| other.each_node.any? { |inner| inner.text.match?(/\b#{name}\b/) } }
      end
    end

    # [nodes] The statements of the wrap function.
    def initialize(nodes)
      @names = nodes.flat_map { |node| node.each_node.flat_map { |inner| inner.text.scan(USE).flatten } }.uniq
      @values = {}
    end

    # Whether each position is the same number in +other+.
    def ==(other)
      values == other.values
    end

    # Whether +text+ gives a position its number, which is then followed.
    def set?(text)
      match = text.match(SET) or return false
      return false unless @names.include?(match[:name])

      @values = @values.merge(match[:name] => (match[:left].to_i + match[:right].to_i).to_s)
      true
    end

    # +text+ with each position written as its number, but for the one that
    # the text sets.
    def numbered(text)
      target = text[/\A(?:int\s+)?(\w+)\s*=(?!=)/, 1]
      Statements.rename(text, @values.except(target))
        .gsub(SUM) { " #{Regexp.last_match(:left).to_i + Regexp.last_match(:right).to_i}" }
    end

    protected

    attr_reader :values
  end
end
