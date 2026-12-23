# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

# Lota takes each form of a call that LÖVE chooses by the types or the
# number of its arguments. What each form does is its own test's to check;
# a form that Lota lacks raises.
class TakenFormsTest < Minitest::Test
  include NativeHelper

  # The calls are made in a Ruby of their own (NativeHelper#ruby_of_its_own,
  # test/native/take_forms.rb) with a home of its own, so neither what they
  # set nor what they write reaches another test.
  def test_each_form_is_taken
    Dir.mktmpdir("lota-forms-") do |home|
      native_test = File.dirname(loaded("lota_native_test"))
      output, status = ruby_of_its_own("-I#{native_test}", File.join(__dir__, "take_forms.rb"),
        environment: TestHome.environment(home))

      assert_predicate status, :success?, output
    end
  end
end
