# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "statements"

module Bindings
  # The statements of a wrap function that returns a table with named fields,
  # or a list of them.
  #
  # LÖVE makes the table with lua_createtable, and sets each field with a push
  # of its value and a lua_setfield that names it (w_getStats,
  # wrap_Graphics.cpp:3227-3264). Ruby sets a field in one step, so Records
  # gives each push its field's name as a third argument. In a list, a
  # lua_rawseti or a lua_settable then takes the whole table
  # (w_getFullscreenModes, wrap_Window.cpp:287-306).
  #
  # The port makes a table on its own a Hash, and each table of a list an Array
  # of its values in LÖVE's order, which takes less time to fill and to read.
  module Records
    # What makes a table with room for named fields alone, rather than for a
    # list's elements.
    CREATES = /\Alua_createtable\s*\(\s*L\s*,\s*0\s*,[^,]+\)\z/m
    SETS = /\Alua_setfield\s*\(\s*L\s*,\s*-2\s*,\s*(?<name>"\w+")\s*\)\z/
    STORES = /\Alua_(?:rawseti|settable)\s*\(/
    # The push of a list's index, for a lua_settable after the table.
    INDEX = /\Alua_pushinteger\s*\(\s*L\s*,\s*\w+\s*\+\s*1\s*\)\z/

    # +nodes+, with a :record node where each table is made and a :stored one
    # where the list takes it.
    def self.read(nodes)
      nodes = nodes.map { |node| node.with(body: read(node.body)) }
      return nodes unless nodes.any? { |node| node.text.match?(SETS) }

      nodes.each_cons(2).filter_map { |node, following| statement(node, following) } + [stored(nodes.last)]
    end

    private_class_method def self.statement(node, following)
      return if node.text.match?(SETS) || (node.text.match?(INDEX) && following.text.match?(CREATES))
      return node.with(kind: :record, text: "") if node.text.match?(CREATES)

      name = following.text[SETS, :name]
      name ? node.with(text: node.text.sub(/\)\z/, ", #{name})")) : stored(node)
    end

    private_class_method def self.stored(node)
      node.text.match?(STORES) ? node.with(kind: :stored, text: "") : node
    end
  end
end
