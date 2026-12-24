# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "lua_functions"

module Bindings
  # The choices the functions LÖVE writes in Lua make between the forms of a
  # call, each written as what makes it of which parameter: "type r table"
  # for type(r) == "table", "nil a" for a test of whether +a+ is given, or
  # "field audio" for a field read from the table of settings.
  class LuaChoices
    # A test of a value's type that picks a form. One with ~= raises for
    # the other types, and so picks none.
    TYPED = /\btype\((\w+)\)\s*==\s*"(\w+)"/
    # A test of whether a value is given: against nil, by its truth, or by
    # the default it takes with or.
    GIVEN = /\b(\w+)\s*[~=]=\s*nil\b|\bif\s+(?:not\s+)?(\w+)\s+then\b|\b(\w+)\s*=\s*\3\s+or\b/
    FIELD = /\bsettings\.(\w+)/
    # A function a Lua file keeps to itself, which its others call.
    LOCAL = /^local function (?<name>\w+)\((?<parameters>[^)]*)\)/
    # A call love.math hands on to its RandomGenerator.
    HANDED_ON = /\brng:(\w+)\(/

    # [functions] Every LuaFunctions::Function of the checkout.
    # [love] The LÖVE checkout the functions were read from.
    def initialize(functions, love)
      @functions = functions.to_h { |function| [function.love_name, function] }
      @love = love
      @lines = {}
    end

    # The choices +function+, a LuaFunctions::Function, makes.
    def of(function)
      text = body(function.file, function.line - 1)
      found = choices(text, function.parameters)
      locals(function.file).each do |name, parameters, local_text|
        found += choices(local_text, parameters) if text.match?(/\b#{name}\(/)
      end
      (found + handed_on(text)).uniq
    end

    private def choices(text, parameters)
      typed = text.scan(TYPED).filter_map { |name, type| "type #{name} #{type}" if parameters.include?(name) }
      given = text.scan(GIVEN).map(&:compact).map(&:first)
      given = given.filter_map { |name| "nil #{name}" if parameters.include?(name) }
      fields = parameters.include?("settings") ? text.scan(FIELD).flatten.map { |name| "field #{name}" } : []
      typed + given + fields
    end

    private def handed_on(text)
      text.scan(HANDED_ON).flatten.flat_map do |name|
        found = @functions["RandomGenerator:#{name}"]
        found ? of(found) : []
      end
    end

    # The text of the function that starts at the line +start+ of +file+, to
    # the end that closes it, at the left margin.
    private def body(file, start)
      rest = lines(file).drop(start)
      rest.take(rest.index { |line| line.match?(/\Aend\b/) }.to_i + 1).join
    end

    private def locals(file)
      lines(file).each_with_index.filter_map do |line, index|
        match = LOCAL.match(line) or next
        [match[:name], match[:parameters].split(",").map(&:strip), body(file, index)]
      end
    end

    private def lines(file)
      @lines[file] ||= File.readlines(File.join(@love, file), encoding: "UTF-8")
    end
  end
end
