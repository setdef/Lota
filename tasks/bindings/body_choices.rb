# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Bindings
  # The choices one Reach::Body makes, each written as what makes it: a test
  # of an argument, such as "lua_istable 1" for lua_istable(L, 1); a field
  # read from a table, such as "field hinting"; a test of a value read from a
  # table, such as "lua_type vsync", or "lua_istable element" for one of its
  # elements; or a read that takes its default for nil, such as
  # "luaL_optnumber 2" for luaL_optnumber(L, 2, 0.0).
  class BodyChoices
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
    # A read that takes its default where it is given nil, as where it is
    # given nothing: Lua's luaL_opt* functions and LÖVE's luax_opt* ones.
    # LÖVE's luax_optmodule and its readers of one kind of setting, such as
    # luax_optbuffersettings, aren't listed: the first reads no argument, and
    # what the others ask of an argument is read in their own bodies.
    OPTIONAL = /
      \b(?<optional>luaL_opt\w+|luax_opt(?:boolean|int|numberclamped(?:01)?))\s*\(\s*L\b\s*,\s*(?<position>(?:[^(),]|\([^()]*\))+)
    /x
    ELEMENT = /\b(?<element>lua_rawgeti|lua_next)\s*\(\s*L\b/
    PATTERN = Regexp.union(FIELD, ELEMENT, OPTIONAL, CHOOSES)

    # The tests of whether an argument is given at all. Of a field, the
    # field's own choice says as much.
    PRESENCE = %w[lua_isnone lua_isnoneornil lua_isnil].freeze
    # The name each variable lua_rawget's key is pushed from holds.
    PUSHED = { "paramstr" => "type" }.freeze
    # The names of the engine's constants each variable of FIELD loops over.
    VARIABLES = { "tname" => /\ABUFFERUSAGE_/, "featureKey" => /\AShader::FEATURE_/ }.freeze

    # [constants] The engine's names, each as [constant, name].
    def initialize(constants)
      @constants = constants
    end

    # The choices of +body+, in order, so that a test of a value counted from
    # the end of the stack is of the field or element read last.
    def of(body)
      reads = []
      body.text.to_enum(:scan, PATTERN).map { Regexp.last_match }.flat_map do |match|
        if match[:element]
          reads << "element"
          []
        elsif match[:optional]
          [defaulted(match, reads)]
        elsif match[:test]
          [tested(match, reads.last, body)].compact
        else
          fields = names(match)
          reads << fields.first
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

    # +match+, a read with a default, as a choice. A position counted from the
    # end of the stack is that of a value pushed after the arguments, so it is
    # named by +reads+, the fields and elements read so far: -2 is the one
    # before the last.
    private def defaulted(match, reads)
      position = match[:position].strip
      from_end = position[/\A\(?-(\w+)/, 1]
      position = reads[-from_end.to_i] || reads.last || position if from_end
      "#{match[:optional]} #{position}"
    end

    # +match+, a test in +body+, as a choice, with +last_read+, the field or
    # element read last, or nil for one that chooses no form: of a method's
    # own object.
    private def tested(match, last_read, body)
      index = match[:index]&.strip
      return if body.object_first && index == "1"

      test = match[:test].sub("totype", "istype")
      if index&.start_with?("-")
        return if PRESENCE.include?(test)

        return "#{test} #{last_read || index}"
      end

      type = (match[:type] || match[:template])&.split("::")&.last
      [test, index, type].compact.join(" ")
    end
  end
end
