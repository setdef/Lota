# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "cpp_source"
require_relative "statements"

module Bindings
  # LÖVE's own C++ outside its wrap files, read for what the wrap functions
  # leave to it: the names its constants stand for, and the functions that
  # read the lua_State themselves, as some of love.physics's do.
  class EngineSources
    # A function that reads the lua_State: a method, or a callback's
    # constructor.
    FUNCTION = /^[^\n;{}]*?\b(?<owner>\w+)::(?<name>\w+)\s*\(\s*lua_State\s*\*[^)]*\)[^{;]*\{/
    # An entry of one of the engine's maps of names: {"msaa",
    # Window::SETTING_MSAA}.
    NAMED = /\{\s*"(\w+)"\s*,\s*((?:\w+::)?(?:SETTING|FEATURE|BUFFERUSAGE)_\w+)\s*\}/

    # A function of FUNCTION: the class it belongs to, and its body.
    class Function < Data.define(:owner, :body)
    end

    # The sources of the LÖVE checkout +love+.
    def self.load(love)
      paths = Dir.glob("src/modules/**/*.cpp", base: love).reject { |path| File.basename(path).start_with?("wrap_") }
      new(paths.map { |path| CppSource.read(File.join(love, path)).text })
    end

    # [texts] The text of each file, its comments blanked.
    def initialize(texts)
      @texts = texts
    end

    # The names the engine gives its constants, each as [constant, name].
    def constants
      @constants ||= @texts.flat_map { |text| text.scan(NAMED).map(&:reverse) }.uniq
    end

    # The function +name+ that a function of the type +type+ reaches, or nil:
    # the type's own, or that of a class it derives from, as CircleShape
    # does from Shape, or that of the one class that has the name.
    def function(name, type)
      candidates = functions.fetch(name, [])
      candidates.find { |found| found.owner == type } || candidates.find { |found| type.end_with?(found.owner) } ||
        (candidates.one? ? candidates.first : nil)
    end

    # Every function by name, since classes share names.
    private def functions
      @functions ||= @texts.flat_map { |text| functions_in(text) }.group_by(&:first).transform_values do |pairs|
        pairs.map(&:last)
      end
    end

    private def functions_in(text)
      text.to_enum(:scan, FUNCTION).map do
        match = Regexp.last_match
        close = Statements.matching(text, match.end(0) - 1)
        [match[:name], Function.new(owner: match[:owner], body: text[(match.end(0))...close])]
      end
    end
  end
end
