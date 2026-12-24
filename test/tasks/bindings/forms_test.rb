# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "bindings_helper"
require_relative "../../../tasks/bindings/choices"
require_relative "../../native/forms"

# Every form of a call that LÖVE chooses has a call in Forms::CALLS
# (test/native/forms.rb), or a reason in ext/lota/bindings.rb why Lota has
# no such form (left_out:). The choices are read from LÖVE's source: its
# wrap files' C++, the engine's C++ that reads the lua_State, and its wrap
# files' Lua (tasks/bindings/choices.rb). So a form that a LÖVE upgrade adds
# fails here until Lota has it.
#
# Among them are the reads that take a default for nil, luaL_optnumber and
# its like, each of which has a call that writes a nil there
# (test/native/forms_defaulted.rb). No choice is read where LÖVE hands a
# call on to another function through luax_convobj, such as newFont's to
# newRasterizer, nor of a value's range or its enum's names.
class FormsListedTest < Minitest::Test
  include BindingsHelper

  def choices
    @choices ||= Bindings::Choices.of(survey, BindingsHelper::LOVE)
  end

  def test_every_form_is_called_or_left_out_with_a_reason
    lists = choices.to_h do |name, tests|
      [name, tests - Forms::CALLS.fetch(name, {}).keys - BindingsHelper.list.left_out(name).keys]
    end

    assert_empty lists.reject { |_name, forms| forms.empty? }
  end

  def test_every_call_and_reason_is_of_a_form_love_has
    left_out = BindingsHelper.list.love_names.to_h { |name| [name, BindingsHelper.list.left_out(name)] }
    stale = [Forms::CALLS, left_out].flat_map { |forms| forms.map { |name, tests| [name, tests.keys - choices.fetch(name, [])] } }

    assert_empty stale.reject { |_name, tests| tests.empty? }
  end
end
