# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "bindings_helper"
require_relative "../../native/forms"

# Every form of a call that LÖVE chooses by its arguments' types, or by how
# many there are, has a call in test/native/forms.rb, or a reason in
# ext/lota/bindings.rb why Lota has no such form (left_out:). The tests that
# choose are read from each wrap function and the functions of its file it
# calls, so a form that a LÖVE upgrade adds fails here until Lota has it. A
# test of whether an argument is given at all (lua_isnoneornil) isn't one of
# them, and neither is one of a value LÖVE took out of a table, whose
# position counts from the end of the stack, nor what the engine's own C++
# does with a lua_State, as some of love.physics's does.
class FormsListedTest < Minitest::Test
  include BindingsHelper

  # A test, or one of LÖVE's helpers that makes one, of the argument at a
  # position: lua_istable(L, 1), luax_istype(L, 2, Data::type), or
  # luax_totype<Quad>(L, 2).
  CHOOSES = /
    \b(?<test>lua_is(?!none|nil\b)\w+|lua_type|lua_gettop|luax_istype|luax_totype|luax_isarrayoftables|luax_can\w+|
      luax_get(?:filedata|data|file)|luax_check(?:standardtransform|coloredstring|matrix|variant)|luax_optbodyforshape)
    \s*(?:<(?<template>[^>]*)>)?\s*\(\s*L\b\s*(?:,\s*(?<index>[^(),]+))?(?:,\s*(?<type>[\w:]+)::type)?
  /x
  CALLED = /\b([A-Za-z_]\w*)\s*\(/

  # The tests that choose +function+'s form, each as forms.rb writes it.
  def choosing(function)
    bodies(function).flat_map do |body|
      body.to_enum(:scan, CHOOSES).filter_map do
        match = Regexp.last_match
        index = match[:index]&.strip
        next if index&.start_with?("-") || (function.type_name && index == "1")

        type = (match[:type] || match[:template])&.split("::")&.last
        [match[:test].sub("totype", "istype"), index, type].compact.join(" ")
      end
    end.uniq
  end

  # The body of +function+, and of each function of its file that it calls.
  def bodies(function)
    by_name = function.wrap.functions.to_h { |sibling| [sibling.name, sibling] }
    queue = [function.definition]
    seen = {}
    while (found = queue.shift)
      next if seen.key?(found.name)

      seen[found.name] = found.body
      queue.concat(found.body.scan(CALLED).flatten.filter_map { |name| by_name[name] })
    end
    seen.values
  end

  def functions
    survey.entries.select { |entry| entry.source == :cpp && entry.translation.name }.map(&:function)
  end

  def test_every_form_is_called_or_left_out_with_a_reason
    lists = functions.to_h do |function|
      accounted = Forms::CALLS.fetch(function.love_name, {}).keys + BindingsHelper.list.left_out(function.love_name).keys
      [function.love_name, choosing(function) - accounted]
    end

    assert_empty lists.reject { |_name, forms| forms.empty? }
  end

  def test_every_call_and_reason_is_of_a_form_love_has
    chosen = functions.to_h { |function| [function.love_name, choosing(function)] }
    left_out = BindingsHelper.list.love_names.to_h { |name| [name, BindingsHelper.list.left_out(name)] }
    stale = [Forms::CALLS, left_out].flat_map { |forms| forms.map { |name, tests| [name, tests.keys - chosen.fetch(name, [])] } }

    assert_empty stale.reject { |_name, tests| tests.empty? }
  end
end
