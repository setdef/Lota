# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

# What the signatures say comes back from the methods that a game gives an
# argument or a block, compared with what each call returns from the engine.
# result_types_test.rb compares the getters that take none.
class ArgumentResultTypesTest < Minitest::Test
  include NativeHelper

  # The calls are made in a Ruby of their own (NativeHelper#ruby_of_its_own,
  # test/native/take_result_calls.rb) with a home of its own, so neither what
  # they set nor what they write reaches another test.
  def test_every_call_returns_what_its_signature_says
    Dir.mktmpdir("lota-results-") do |home|
      native_test = File.dirname(loaded("lota_native_test"))
      output, status = ruby_of_its_own("-I#{native_test}", File.join(__dir__, "take_result_calls.rb"),
        environment: TestHome.environment(home))

      assert_predicate status, :success?, output
    end
  end
end
