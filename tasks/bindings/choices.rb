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
      helpers = shared_helpers(love)
      reader = BodyChoices.new(engine.constants)
      named.select { |entry| entry.source == :cpp }.to_h do |entry|
        found = Reach.new(entry.function, helpers, engine).bodies.flat_map { |body| reader.of(body) }
        [entry.function.love_name, found.uniq]
      end
    end

    # The functions LÖVE's wrap files share through their headers, by name:
    # those a header defines, and those it declares that its wrap file
    # defines, as luax_writebufferdata is, each with the functions of its own
    # file, which it may call.
    def self.shared_helpers(love)
      Dir.glob("src/modules/**/wrap_*.h", base: love).each_with_object({}) do |header, helpers|
        declared = CppSource.read(File.join(love, header))
        helpers.update(WrapFile.new(declared).functions.to_h { |function| [function.name, [function]] })
        helpers.update(declared_helpers(love, header, declared.text))
      end
    end

    # The functions the wrap file of +header+, whose text is +text+, defines
    # and +header+ declares.
    def self.declared_helpers(love, header, text)
      path = File.join(love, header.sub(/h\z/, "cpp"))
      return {} unless File.exist?(path)

      functions = WrapFile.new(CppSource.read(path)).functions
      shared = functions.select { |function| text.match?(/\b#{function.name}\s*\(\s*lua_State\b[^{]*;/) }
      shared.to_h { |function| [function.name, [function, *functions]] }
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
