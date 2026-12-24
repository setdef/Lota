# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "body_choices"
require_relative "love_engine"
require_relative "lua_choices"
require_relative "reach"
require_relative "survey"
require_relative "wrap_file"

module Bindings
  # The choices LÖVE's code makes between the forms of a call, the reads that
  # take a default for nil among them, read from its source, of every
  # function that has a Ruby name. The forms test compares
  # them with the calls Lota is known to take (test/native/forms.rb) and with
  # the forms ext/lota/bindings.rb leaves out, so a choice that a LÖVE
  # upgrade adds fails until Lota has its forms.
  module Choices
    # The choices of each function of +survey+ that has a Ruby name, by
    # LÖVE's name for it, such as "love.graphics.draw". +love+ is the LÖVE
    # checkout the survey read.
    def self.of(survey, love)
      named = survey.entries.select { |entry| entry.translation.name }
      in_cpp(named, love).merge(in_lua(named, love)) { |_name, wrapped, written| wrapped | written }
    end

    # The choices of each function of +named+, survey entries, that LÖVE
    # writes in C++, by LÖVE's name for it.
    def self.in_cpp(named, love)
      engine = LoveEngine.load(love)
      helpers = header_helpers(love)
      reader = BodyChoices.new(engine.constants)
      named.select { |entry| entry.source == :cpp }.to_h do |entry|
        found = Reach.new(entry.function, helpers, engine).bodies.flat_map { |body| reader.of(body) }
        [entry.function.love_name, found.uniq]
      end
    end

    # The functions LÖVE's wrap headers define, by name.
    def self.header_helpers(love)
      paths = Dir.glob("src/modules/**/wrap_*.h", base: love)
      paths.flat_map { |path| WrapFile.new(CppSource.read(File.join(love, path))).functions }.to_h do |function|
        [function.name, function]
      end
    end

    # The choices of each function of +named+ that LÖVE writes in Lua, by
    # LÖVE's name for it.
    def self.in_lua(named, love)
      functions = named.select { |entry| entry.source == :lua }.map(&:function)
      lua = LuaChoices.new(functions, love)
      functions.to_h { |function| [function.love_name, lua.of(function)] }
    end
  end
end
