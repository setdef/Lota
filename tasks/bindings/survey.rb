# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "analysis"
require_relative "catalog"
require_relative "lua_functions"
require_relative "rules"

module Bindings
  # LÖVE's whole Lua API, read and translated.
  #
  # Each story binds a few more LÖVE functions, and each first asks which
  # of them fit no rule or several. Answering for
  # one function at a time misses what only shows across the API: two
  # functions that translate to one Ruby name, or a verb pair that rule 11
  # has not decided. Survey reads every function once, from the wrap files
  # and the wrap Lua, translates it, and then looks across the results.
  class Survey
    # One function of the API.
    #
    # [function] A Catalog::LoveFunction or LuaFunctions::Function.
    # [analysis] Its Analysis, or nil for a function with no C++ body in a
    #   wrap file.
    # [translation] Its Rules::Translation.
    # [source] :cpp (a wrap_*.cpp function), :lua (a wrap_*.lua function),
    #   or :outside (a table entry whose C++ is outside the wrap files).
    class Entry < Data.define(:function, :analysis, :translation, :source)
      # Whether the parser read this function.
      def readable?
        source == :cpp && analysis.readable?
      end

      # Every collision, the translation's and the survey's.
      def collisions
        translation.collisions
      end
    end

    attr_reader :catalog, :entries

    # Surveys the LÖVE checkout at +root+.
    def self.load(root)
      new(Catalog.load(root), LuaFunctions.load(root))
    end

    # [catalog] A Catalog.
    # [lua_functions] LuaFunctions::Function objects.
    def initialize(catalog, lua_functions)
      @catalog = catalog
      typed = catalog.functions.select { |function| function.type_name && function.lua_name == "getType" }
      @rules = Rules.new(types: catalog.types, typed: typed.map(&:type_name))
      @entries = catalog.functions.map { |function| cpp_entry(function) } +
        lua_functions.map { |function| Entry.new(function:, analysis: nil, translation: @rules.translate(function, nil), source: :lua) }
      across
    end

    # The LuaFunctions::Function that replaces the C++ wrap function
    # +love_name+, as SoundData:getSample's LuaJIT code replaces
    # w_SoundData_getSample, or nil when LÖVE runs the C++ or defines the
    # function in Lua alone.
    def replaced_by_lua(love_name)
      @replaced ||= begin
        cpp = entries.select { |entry| entry.source == :cpp }.map { |entry| entry.function.love_name }
        entries.select { |entry| entry.source == :lua && cpp.include?(entry.function.love_name) }
          .to_h { |entry| [entry.function.love_name, entry.function] }
      end
      @replaced[love_name]
    end

    # The Ruby classes of the LÖVE types that have getType, by the scope
    # rule 34 gives their getType, sorted: those that answer get_type and
    # have no type.
    def typed_classes
      entries.select { |entry| entry.function.lua_name == "getType" && entry.translation.rules.include?(34) }
        .map { |entry| entry.translation.scope }.uniq.sort
    end

    # The entry for +love_name+ (love.graphics.getWidth, Texture:isCanvas).
    def [](love_name)
      @by_name ||= entries.group_by { |entry| entry.function.love_name }
      @by_name.fetch(love_name) { raise KeyError, "LÖVE has no function #{love_name} in its wrap files" }.first
    end

    # The Translation that names +entry+'s binding: its own, or, for one of
    # LÖVE's internals, which rule 22 gives no name in Lota's API, that of its
    # name without the underscore.
    def binding_translation(entry)
      return entry.translation unless entry.translation.rules.include?(22)

      function = entry.function.with(lua_name: entry.function.lua_name.delete_prefix("_"))
      @rules.translate(function, entry.analysis)
    end

    private def cpp_entry(function)
      return Entry.new(function:, analysis: nil, translation: @rules.translate(function, nil), source: :outside) unless function.definition

      analysis = Analysis.new(function.definition, function.wrap.source, helpers: catalog.helpers,
        siblings: function.wrap.functions.to_h { |sibling| [sibling.name, sibling] })
      Entry.new(function:, analysis:, translation: @rules.translate(function, analysis), source: :cpp)
    end

    # The collisions that only show across functions.
    private def across
      clashes
      ruby_methods
      pairs
    end

    # Two LÖVE functions that become one Ruby name in one place. LÖVE's
    # Lua functions often replace a C++ one of the same name, which is no
    # clash.
    private def clashes
      named = entries.select { |entry| entry.translation.name }
      named.group_by { |entry| entry.translation.ruby_name }.each_value do |group|
        names = group.map { |entry| entry.function.lua_name }.uniq
        next if names.size < 2

        group.each do |entry|
          others = (names - [entry.function.lua_name]).join(", ")
          add(entry, :several_rules, [13], "becomes #{entry.translation.ruby_name}, as #{others} does too")
        end
      end
    end

    # A name Ruby already gives every object or module, or a keyword.
    private def ruby_methods
      object = Object.public_instance_methods.map(&:to_s)
      mod = Module.public_instance_methods.map(&:to_s)
      entries.each do |entry|
        name = entry.translation.name or next
        builtin = entry.translation.singleton ? mod : object
        owner = entry.translation.singleton ? "Module" : "Object"
        if builtin.include?(name)
          add(entry, :several_rules, [13], "becomes #{name}, which overrides #{owner}##{name}, and Ruby the " \
            "language comes before the rules")
        elsif Rules::KEYWORDS.include?(name)
          add(entry, :several_rules, [13], "becomes #{name}, a Ruby keyword")
        elsif !entry.translation.singleton && Rules::OBJECT_METHODS.include?(name)
          rule = Rules::OBJECT_METHOD_RULES.fetch(name)
          add(entry, :several_rules, (entry.translation.rules & [3, 13]) + [rule],
            "becomes #{name}, which rule #{rule} gives every LÖVE object for Object:type and Object:typeOf")
        end
      end
    end

    # Verbs that open and close a pair in one place (rule 11).
    private def pairs
      entries.group_by { |entry| entry.translation.scope + (entry.translation.singleton ? "." : "#") }.each_value do |group|
        names = group.map { |entry| entry.function.lua_name }
        Rules::ANTONYMS.each do |opener, closer|
          group.select { |entry| verb(entry, opener) }.each do |entry|
            rest = entry.function.lua_name.delete_prefix(opener)
            next unless names.include?("#{closer}#{rest}")

            pair(entry, opener, closer, rest)
          end
        end
      end
    end

    private def pair(entry, opener, closer, rest)
      opening = entry.function.love_name
      closing = opening.sub(/(?<=[.:])#{opener}#{rest}\z/, "#{closer}#{rest}")
      return if Rules::NOT_PAIRS[opening] == closing

      if Rules::PAIRS[opening] == closing
        returns = entry.analysis&.pushes&.reject { |push| push.kind == :argument }&.map(&:kind)&.uniq
        return if returns.nil? || returns.empty?

        add(entry, :several_rules, [11], "opens a rule 11 pair but returns #{returns.join(', ')}, so the block " \
          "form has nothing to yield when it fails without raising")
      else
        add(entry, :open, [11], "#{opener}#{rest} and #{closer}#{rest} may be an explicit pair, which rule 11 " \
          "has not decided")
      end
    end

    private def verb(entry, opener)
      entry.function.lua_name.match?(/\A#{opener}(?:[A-Z]\w*)?\z/)
    end

    private def add(entry, kind, rules, why)
      entry.translation.collisions << Rules::Collision.new(kind:, rules:, why:)
    end
  end
end
