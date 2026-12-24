# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "bindings_helper"
require_relative "../../../tasks/bindings/choices"
require_relative "../../native/forms"

# Every form of a call that LÖVE chooses by its arguments' types, by how
# many there are, or by what a table holds, has a call in
# test/native/forms.rb, or a reason in ext/lota/bindings.rb why Lota has no
# such form (left_out:). The choices are read from LÖVE's source
# (tasks/bindings/choices.rb), so a form that a LÖVE upgrade adds fails here
# until Lota has it. A test of whether an argument is given at all
# (lua_isnoneornil) isn't one of them, and neither is what the engine's own
# C++ does with a lua_State, as some of love.physics's does.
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
