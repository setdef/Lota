# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "cpp_source"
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
      names = constants(love)
      functions = survey.entries.select { |entry| entry.source == :cpp && entry.translation.name }.map(&:function)
      functions.to_h { |function| [function.love_name, new(function, names).choices] }
    end

    # The name the engine gives each of its constants, as [constant, name].
    def self.constants(love)
      sources = Dir.glob("src/modules/**/*.cpp", base: love).reject { |path| File.basename(path).start_with?("wrap_") }
      sources.flat_map { |path| CppSource.read(File.join(love, path)).text.scan(NAMED).map(&:reverse) }.uniq
    end

    # [function] A Catalog::LoveFunction.
    # [constants] The engine's names, as constants returns them.
    def initialize(function, constants)
      @function = function
      @constants = constants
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
      body.to_enum(:scan, Regexp.union(FIELD, ELEMENT, CHOOSES)).map { Regexp.last_match }.flat_map do |match|
        if match[:element]
          read = "element"
          []
        elsif match[:test]
          [described(match, read)].compact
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

    # +match+, a test, as a choice, with +read+, the field or element read
    # last, or nil for one that chooses no form: of a method's own object.
    private def described(match, read)
      index = match[:index]&.strip
      return if @function.type_name && index == "1"

      test = match[:test].sub("totype", "istype")
      if index&.start_with?("-")
        return if PRESENCE.include?(test)

        return "#{test} #{read || index}"
      end

      type = (match[:type] || match[:template])&.split("::")&.last
      [test, index, type].compact.join(" ")
    end

    # The body of the function, and of each function of its file that it
    # calls.
    private def bodies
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
  end
end
