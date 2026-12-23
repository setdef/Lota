# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

# What each type of a binding's parameters takes (ext/lota/native/
# arguments.hpp). Rice converts the values Lota::Lua doesn't, so a release of
# Rice that takes or refuses another value than these fails here.
class ParameterTypesTest < Minitest::Test
  include NativeHelper

  NEITHER = [nil, true, false, :ten, [10], { ten: 10 }, Object.new].freeze

  def test_a_number_takes_numbers_and_the_text_lua_reads_as_one
    { 2 => 2.0, 2.5 => 2.5, "2.5" => 2.5, " 0x10 " => 16.0 }.each do |given, number|
      assert_equal number, LotaNativeTest.read_number(given), given.inspect
    end
    [*NEITHER, "ten", ""].each { |given| assert_refused(:read_number, given) }
  end

  def test_a_whole_number_is_cut_toward_zero
    { 2 => 2, 2.9 => 2, -2.9 => -2, "2.9" => 2, "-0x10" => -16 }.each do |given, number|
      assert_equal number, LotaNativeTest.read_whole_number(given), given.inspect
    end
    [*NEITHER, "ten", ""].each { |given| assert_refused(:read_whole_number, given) }
  end

  def test_only_a_number_takes_no_text
    assert_equal [2.0, 2.5], [2, 2.5].map { |given| LotaNativeTest.read_only_a_number(given) }
    [*NEITHER, "2"].each { |given| assert_refused(:read_only_a_number, given) }
  end

  def test_text_takes_strings_and_numbers_as_lua_writes_them
    { "Score" => "Score", 42 => "42", 10.0 => "10", 0.1 => "0.1" }.each do |given, text|
      assert_equal text, LotaNativeTest.read_text(given)
    end
    NEITHER.each { |given| assert_refused(:read_text, given) }
  end

  def test_only_text_takes_no_number
    assert_equal "42", LotaNativeTest.read_only_text("42")
    [*NEITHER, 42, 0.1].each { |given| assert_refused(:read_only_text, given) }
  end

  # Every binding is checked so as the extension loads, since a call that
  # leaves the argument out is the only other thing that would show it.
  def test_a_default_of_another_type_than_its_parameters_raises_where_its_defined
    error = assert_raises(StandardError) { LotaNativeTest.define_a_wrong_default }

    assert_equal "The default of number in wrong_default has another type than the parameter.", error.message
  end

  private def assert_refused(reader, given)
    assert_raises(TypeError, "#{reader} took #{given.inspect}") { LotaNativeTest.public_send(reader, given) }
  end
end
