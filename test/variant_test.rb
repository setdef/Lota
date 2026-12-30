# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/variant"

module Lota
  # Lota::Variant: the tokens a value crosses between Ruby and the engine
  # in, as luax_checkvariant reads a Lua value and luax_pushvariant makes
  # one again (vendor/love/src/common/runtime.cpp:732-871). That the engine
  # carries them is test/native/event_poll_test.rb's to prove.
  class VariantTest < Minitest::Test
    def test_a_table_is_its_pairs_in_order_after_its_count
      assert_equal [:table, 2, 1.0, "a", 2.0, :table, 1, "k", true], Variant.tokens(["a", { k: true }])
      assert_equal [nil], Variant.tokens(nil)
      assert_equal [0.5], Variant.tokens(1/2r)
    end

    # A pair of unknown type makes its table so (runtime.cpp:794-818), and
    # each table it is in.
    def test_a_table_with_a_function_in_it_is_one_unknown_token
      assert_equal [:unknown], Variant.tokens([1, [2, [-> {}]]])
      assert_equal [:unknown], Variant.tokens({ 1.method(:+) => 1 })
    end

    def test_what_tokens_write_read_gives_back_as_the_queue_does
      assert_equal [1.0, { "k" => [true, nil] }, []], read([1, { k: [true, nil] }, {}])
      assert_equal({ 1.0 => "a", 3.0 => "c" }, read({ 1 => "a", 3 => "c" }))
      assert_equal %w[a b], read({ 2 => "b", 1 => "a" })
    end

    # luax_pushvariant sets each pair in turn, so of two keys that become one
    # the later wins (runtime.cpp:847-863), and the table they make may be
    # a sequence.
    def test_keys_that_become_one_keep_the_later_value
      assert_equal ["b"], read({ 1 => "a", 1.0 => "b" })
      assert_equal({ "k" => 2.0 }, read({ "k" => 1, :k => 2 }))
    end

    def test_tokens_that_are_not_one_value_are_refused
      [[], [:table], [:table, 1, 1.0], [1.0, 2.0], [:unknown], [:table, "1"], [:table, -1, nil]].each do |tokens|
        assert_raises(ArgumentError, tokens.inspect) { Variant.read(tokens) }
      end
    end

    def test_only_the_values_a_table_can_hold_are_values
      assert Variant.value?(1/2r)
      refute Variant.value?(Complex(1, 2))
      refute Variant.value?(::Object.new)
      assert_raises(TypeError) { Variant.tokens([Complex(1, 2)]) }
    end

    private def read(value) = Variant.read(Variant.tokens(value))
  end
end
