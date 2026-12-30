# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "calls"
require_relative "statements"

module Bindings
  # The statements of a wrap function, with those of the helpers it calls
  # written in their place.
  #
  # Some of LÖVE's wrap files keep a check that several of their functions
  # make in a helper, which takes the lua_State, reads arguments from it,
  # and returns a value: w__optMipmap reads a mipmap for each size of a
  # Texture (wrap_Texture.cpp:44-57), and luax_checksensortype a sensor's
  # type (wrap_Sensor.cpp:31-40). A binding has no stack to hand on, so the
  # helper's statements go before the one that calls it, with the call's
  # arguments for its parameters, and its result takes the call's place.
  # What reads the statements then finds the helper's reads and errors where
  # LÖVE makes them.
  #
  # Only a helper that returns at its end alone, and returns a local
  # variable, is written in: a return anywhere else would leave the wrap
  # function too.
  class HelperCalls
    # A helper that can be written in.
    #
    # [parameters] The names of its parameters after the lua_State.
    # [statements] Its statements, but for the return.
    # [result] The local variable it returns.
    class Helper < Data.define(:parameters, :statements, :result)
      # The names of the variables it declares.
      def locals
        statements.filter_map { |node| node.text[LOCAL, :name] if node.kind == :expression }
      end
    end

    # A declaration of a local variable, up to its initializer.
    LOCAL = /\A(?:const\s+)?[\w:]+(?:<[^;=()]*>)?(?:\s*[*&]+\s*|\s+)(?<name>[A-Za-z_]\w*)\s*(?:=|\(|\z)/

    # [functions] The WrapFile::Functions of the wrap file, by name.
    # [source] Their CppSource.
    # [known] The names of the helpers read as they are, such as those that
    #   check an argument's class (Catalog#helpers).
    def initialize(functions, source, known: [])
      @functions = functions
      @source = source
      @known = known
      @helpers = {}
    end

    # +nodes+, with each call of a helper written out.
    def written_out(nodes)
      names = nodes.flat_map { |node| node.each_node.flat_map { |inner| inner.text.scan(/[A-Za-z_]\w*/) } }.uniq
      write_out(nodes, names)
    end

    private def write_out(nodes, taken)
      nodes.flat_map do |node|
        inner = node.with(body: write_out(node.body, taken), alternative: write_out(node.alternative, taken))
        call = %i[expression return].include?(node.kind) && helper_call(node.text)
        call ? replaced(inner, call, taken) : [inner]
      end
    end

    private def helper_call(text)
      Calls.in(text).find { |call| call.lua? && call.arguments.size > 1 && helper(call.name) }
    end

    # The statements of the helper +call+ calls, then +node+ with the
    # helper's result in place of the call. Where +node+ only declares a
    # variable to hold the result, the helper's own variable takes its name
    # instead.
    private def replaced(node, call, taken)
      helper = helper(call.name)
      before = node.text[0...(call.offset)]
      after = node.text[(Statements.matching(node.text, node.text.index("(", call.offset)) + 1)..]
      declared = before[LOCAL, :name] if after.empty? && before.end_with?("= ")
      names = helper.parameters.zip(call.arguments.drop(1)).to_h
      helper.locals.each { |local| names[local] = untaken(local, taken) }
      names[helper.result] = declared if declared
      statements = helper.statements.map { |statement| statement.map_text { |text| Statements.rename(text, names) } }
      return statements if declared

      [*statements, node.with(text: "#{before}#{names.fetch(helper.result)}#{after}")]
    end

    # +name+, or +name+ with the first number that no other name in the
    # wrap function has, which is then taken.
    private def untaken(name, taken)
      free = [name].chain((2..).lazy.map { |number| "#{name}#{number}" }).find { |candidate| !taken.include?(candidate) }
      taken << free
      free
    end

    # The Helper +name+, or nil where it isn't a function of the wrap file
    # that can be written in.
    private def helper(name)
      @helpers.fetch(name) { @helpers[name] = @known.include?(name) ? nil : read(@functions[name]) }
    end

    private def read(function)
      return unless function

      *statements, last = Statements.parse(function.body, function.body_offset, @source)
      returns = [*statements, last].compact.flat_map { |node| node.each_node.select { |inner| inner.kind == :return } }
      return unless returns.one? && returns.first.equal?(last)

      parameters = function.signature.split(",").drop(1).map { |parameter| parameter[/(\w+)\s*\z/, 1] }
      helper = Helper.new(parameters:, statements:, result: last.text)
      helper if helper.locals.include?(helper.result)
    end
  end
end
