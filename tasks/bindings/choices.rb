# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "cpp_source"
require_relative "lua_choices"
require_relative "statements"
require_relative "survey"

module Bindings
  # The choices LÖVE's code makes between the forms of a call, read from
  # its source, each written as what makes it: a test of an argument, such
  # as "lua_istable 1" for lua_istable(L, 1); a field read from a table,
  # such as "field hinting"; or a test of a value read from a table, such
  # as "lua_type vsync", or "lua_istable element" for one of its elements.
  # The forms test compares them
  # with the calls Lota is known to take (test/native/forms.rb) and with
  # the forms ext/lota/bindings.rb leaves out, so a choice that a LÖVE
  # upgrade adds fails until Lota has its forms.
  class Choices
    # A test, or one of LÖVE's helpers that makes one, of the argument at a
    # position: lua_istable(L, 1), luax_istype(L, 2, Data::type), or
    # luax_totype<Quad>(L, 2).
    CHOOSES = /
      \b(?<test>lua_is\w+|lua_type|lua_gettop|luax_istype|luax_totype|luax_isarrayoftables|luax_can\w+|
        luax_get(?:filedata|data|file)|luax_check(?:standardtransform|coloredstring|matrix|variant)|luax_optbodyforshape)
      \s*(?:<(?<template>[^>]*)>)?\s*\(\s*L\b\s*(?:,\s*(?<index>[^(),]+))?(?:,\s*(?<type>[\w:]+)::type)?
    /x
    # A field read from a table: by lua_getfield, one of LÖVE's helpers that
    # reads a flag (luax_boolflag(L, 1, "depth", false)), or lua_rawget. Its
    # name is a string, a constant the engine names, or a variable.
    FIELD = /
      (?:\b(?:lua_getfield|luax_(?:bool|int|number|checkbool|checkint|checkunset)flag)\s*\(\s*L\s*,\s*[^,()]+,\s*
      (?:"(?<name>\w+)"|(?:settingName|Texture::getConstant)\s*\(\s*(?<constant>\w+::\w+)\s*\)|(?<variable>\w+))|
      \blua_pushstring\s*\(\s*L\s*,\s*(?<pushed>\w+)\s*\)\s*;\s*lua_rawget\b)
    /x
    # The tests of whether an argument is given at all. Of a field, the
    # field's own choice says as much.
    PRESENCE = %w[lua_isnone lua_isnoneornil lua_isnil].freeze
    ELEMENT = /\b(?<element>lua_rawgeti|lua_next)\s*\(\s*L\b/
    CALLED = /\b([A-Za-z_]\w*)\s*\(/
    # A function of the engine's own C++ that reads the lua_State itself,
    # as some of love.physics's do, and a call of one: a method, a
    # callback's constructor, or, between the engine's, a plain call.
    ENGINE = /^[^\n;{}]*?\b(?<owner>\w+)::(?<name>\w+)\s*\(\s*lua_State\s*\*[^)]*\)[^{;]*\{/
    METHOD_CALLED = /(?:->|\.)(\w+)\s*\(\s*L\b|\b(\w+Callback)\s+\w+\s*\(\s*L\b/

    # A body of C++, and whether its first argument is the object a method
    # was called on: an engine function is handed the arguments without it.
    class Body < Data.define(:text, :object_first)
    end

    # A function of ENGINE: the class it belongs to, and its body.
    class Engine < Data.define(:owner, :body)
    end

    # The name each variable lua_rawget's key is pushed from holds.
    PUSHED = { "paramstr" => "type" }.freeze
    # The names of the engine's constants each variable of FIELD loops over.
    VARIABLES = { "tname" => /\ABUFFERUSAGE_/, "featureKey" => /\AShader::FEATURE_/ }.freeze
    # An entry of one of the engine's maps of names: {"msaa",
    # Window::SETTING_MSAA}.
    NAMED = /\{\s*"(\w+)"\s*,\s*((?:\w+::)?(?:SETTING|FEATURE|BUFFERUSAGE)_\w+)\s*\}/

    # The choices of each function of +survey+ that has a Ruby name, by
    # LÖVE's name for it, such as "love.graphics.draw". +love+ is the LÖVE
    # checkout the survey read.
    def self.of(survey, love)
      sources = engine_sources(love)
      names = sources.flat_map { |text| text.scan(NAMED).map(&:reverse) }.uniq
      engine = engine_functions(sources)
      named = survey.entries.select { |entry| entry.translation.name }
      found = named.select { |entry| entry.source == :cpp }.to_h do |entry|
        [entry.function.love_name, new(entry.function, names, engine).choices]
      end
      found.merge(in_lua(named, love)) { |_name, wrapped, written| wrapped | written }
    end

    # The choices of each function of +named+, survey entries, that LÖVE
    # writes in Lua, by LÖVE's name for it.
    def self.in_lua(named, love)
      functions = named.select { |entry| entry.source == :lua }.map(&:function)
      lua = LuaChoices.new(functions, love)
      functions.to_h { |function| [function.love_name, lua.of(function)] }
    end

    # The text of each of the engine's own C++ files under +love+.
    def self.engine_sources(love)
      paths = Dir.glob("src/modules/**/*.cpp", base: love).reject { |path| File.basename(path).start_with?("wrap_") }
      paths.map { |path| CppSource.read(File.join(love, path)).text }
    end

    # The functions of +sources+ that read the lua_State, by name, as
    # [name => Engine objects], since classes share names.
    def self.engine_functions(sources)
      found = sources.flat_map do |text|
        text.to_enum(:scan, ENGINE).map do
          match = Regexp.last_match
          close = Statements.matching(text, match.end(0) - 1)
          [match[:name], Engine.new(owner: match[:owner], body: text[(match.end(0))...close])]
        end
      end
      found.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    end

    # [function] A Catalog::LoveFunction.
    # [constants] The engine's names, each as [constant, name].
    # [engine] The engine's functions, as engine_functions returns them.
    def initialize(function, constants, engine)
      @function = function
      @constants = constants
      @engine = engine
    end

    # What chooses the function's form, or the value of one of its
    # arguments.
    def choices
      bodies.flat_map { |body| choices_in(body) }.uniq
    end

    # The fields and tests of +body+, in order, so that a test of a value
    # counted from the end of the stack is of the field or element read
    # last.
    private def choices_in(body)
      read = nil
      body.text.to_enum(:scan, Regexp.union(FIELD, ELEMENT, CHOOSES)).map { Regexp.last_match }.flat_map do |match|
        if match[:element]
          read = "element"
          []
        elsif match[:test]
          [described(match, read, body)].compact
        else
          fields = names(match)
          read = fields.first
          fields.map { |name| "field #{name}" }
        end
      end
    end

    private def names(match)
      return [match[:name]] if match[:name]
      return [PUSHED.fetch(match[:pushed])] if match[:pushed]

      wanted = match[:constant] ? match[:constant].method(:==) : VARIABLES.fetch(match[:variable]).method(:match?)
      @constants.filter_map { |constant, name| name if wanted.call(constant) }.tap do |found|
        raise KeyError, "the engine names no constant of #{match[0]}" if found.empty?
      end
    end

    # +match+, a test in +body+, as a choice, with +read+, the field or
    # element read last, or nil for one that chooses no form: of a method's
    # own object.
    private def described(match, read, body)
      index = match[:index]&.strip
      return if body.object_first && index == "1"

      test = match[:test].sub("totype", "istype")
      if index&.start_with?("-")
        return if PRESENCE.include?(test)

        return "#{test} #{read || index}"
      end

      type = (match[:type] || match[:template])&.split("::")&.last
      [test, index, type].compact.join(" ")
    end

    # The body of the function, of each function of its file that it calls,
    # and of each of the engine's that reads the lua_State for them.
    private def bodies
      wrapped = wrapped_bodies
      wrapped.map { |text| Body.new(text:, object_first: !@function.type_name.nil?) } +
        engine_bodies(wrapped).map { |text| Body.new(text:, object_first: false) }
    end

    private def wrapped_bodies
      by_name = @function.wrap.functions.to_h { |sibling| [sibling.name, sibling] }
      queue = [@function.definition]
      seen = {}
      while (found = queue.shift)
        next if seen.key?(found.name)

        seen[found.name] = found.body
        queue.concat(found.body.scan(CALLED).flatten.filter_map { |name| by_name[name] })
      end
      seen.values
    end

    # The bodies of the engine's functions that +wrapped+ call, and that
    # those call in turn.
    private def engine_bodies(wrapped)
      queue = wrapped.flat_map { |text| text.scan(METHOD_CALLED).flatten.compact }
      seen = {}
      while (name = queue.shift)
        next if seen.key?(name)

        body = engine_function(name)&.body or next
        seen[name] = body
        queue.concat(body.scan(METHOD_CALLED).flatten.compact + body.scan(/\b(\w+)\s*\(\s*L\b/).flatten)
      end
      seen.values
    end

    # The engine's function +name+ that the function reaches: its type's, or
    # a class its type derives from, as CircleShape does from Shape, or the
    # one class that has it.
    private def engine_function(name)
      candidates = @engine.fetch(name, [])
      type = @function.type_name.to_s
      candidates.find { |found| found.owner == type } || candidates.find { |found| type.end_with?(found.owner) } ||
        (candidates.one? ? candidates.first : nil)
    end
  end
end
