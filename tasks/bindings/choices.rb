# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "survey"

module Bindings
  # The choices LÖVE's code makes between the forms of a call, read from
  # its source, each written as the test that makes it, such as
  # "lua_istable 1" for lua_istable(L, 1). The forms test compares them
  # with the calls Lota is known to take (test/native/forms.rb) and with
  # the forms ext/lota/bindings.rb leaves out, so a choice that a LÖVE
  # upgrade adds fails until Lota has its forms.
  class Choices
    # A test, or one of LÖVE's helpers that makes one, of the argument at a
    # position: lua_istable(L, 1), luax_istype(L, 2, Data::type), or
    # luax_totype<Quad>(L, 2).
    CHOOSES = /
      \b(?<test>lua_is(?!none|nil\b)\w+|lua_type|lua_gettop|luax_istype|luax_totype|luax_isarrayoftables|luax_can\w+|
        luax_get(?:filedata|data|file)|luax_check(?:standardtransform|coloredstring|matrix|variant)|luax_optbodyforshape)
      \s*(?:<(?<template>[^>]*)>)?\s*\(\s*L\b\s*(?:,\s*(?<index>[^(),]+))?(?:,\s*(?<type>[\w:]+)::type)?
    /x
    CALLED = /\b([A-Za-z_]\w*)\s*\(/

    # The choices of each function of +survey+ that has a Ruby name, by
    # LÖVE's name for it, such as "love.graphics.draw".
    def self.of(survey)
      functions = survey.entries.select { |entry| entry.source == :cpp && entry.translation.name }.map(&:function)
      functions.to_h { |function| [function.love_name, new(function).choices] }
    end

    # [function] A Catalog::LoveFunction.
    def initialize(function)
      @function = function
    end

    # The tests that choose the function's form.
    def choices
      bodies.flat_map { |body| tests_in(body) }.uniq
    end

    private def tests_in(body)
      body.to_enum(:scan, CHOOSES).filter_map { described(Regexp.last_match) }
    end

    # +match+, a test, as a choice, or nil for one that chooses no form: of
    # a value counted from the end of the stack, or of a method's own
    # object.
    private def described(match)
      index = match[:index]&.strip
      return if index&.start_with?("-") || (@function.type_name && index == "1")

      type = (match[:type] || match[:template])&.split("::")&.last
      [match[:test].sub("totype", "istype"), index, type].compact.join(" ")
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
