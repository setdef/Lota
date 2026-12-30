# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "lota/restart"

module Lota
  # The value a restart hands the next run, as Lota::Restart keeps it: nil,
  # booleans, numbers, strings, and tables of them, as the event queue
  # carries them, and anything else is refused. That a restart starts the
  # game again is test/native/in_process_restart_test.rb's to prove.
  class RestartTest < Minitest::Test
    def roundtrip(value)
      Restart.dup.__send__(:keep, value).first
    end

    def test_nil_booleans_numbers_and_strings_cross_as_they_are
      assert_nil roundtrip(nil)
      assert_same true, roundtrip(true)
      assert_same false, roundtrip(false)
      assert_equal 2.5, roundtrip(2.5)
      assert_equal "café\nline: \"quoted\"", roundtrip("café\nline: \"quoted\"")
      assert_equal "", roundtrip("")
    end

    def test_every_float_crosses_with_its_bits
      assert_predicate roundtrip(Float::NAN), :nan?
      assert_equal Float::INFINITY, roundtrip(Float::INFINITY)
      assert_equal(-Float::INFINITY, roundtrip(-Float::INFINITY))
      assert_equal 0.1, roundtrip(0.1)
      assert_equal "-0.0", roundtrip(-0.0).to_s
      assert_equal 1.0e-310, roundtrip(1.0e-310)
    end

    def test_an_integer_crosses_as_a_float_and_a_symbol_as_a_string
      assert_equal 7.0, roundtrip(7)
      assert_instance_of Float, roundtrip(7)
      assert_equal "name", roundtrip(:name)
    end

    def test_a_string_that_is_not_utf8_keeps_its_bytes
      bytes = roundtrip("\xff\x00".b)

      assert_equal [0xff, 0x00], bytes.bytes
    end

    # A table crosses as the event queue gives one back: keys 1 to n make an
    # Array, and any others a Hash, with numbers as Floats and Symbols as
    # Strings, keys and values alike.
    def test_tables_cross_as_the_queue_gives_them_back
      assert_equal [1.0, "two", [true, nil], []], roundtrip([1, :two, [true, nil], {}])
      assert_equal({ "name" => "Ada", 0.0 => false, true => { "deep" => [2.5] }, nil => "nil key" },
        roundtrip({ :name => "Ada", 0 => false, true => { deep: [2.5] }, nil => "nil key" }))
      assert_equal %w[a b], roundtrip({ 2 => "b", 1 => "a" })
      assert_equal({ 1.0 => "a", 3.0 => "c" }, roundtrip({ 1 => "a", 3 => "c" }))
    end

    def test_a_string_in_a_table_keeps_its_bytes_and_is_utf8
      key, value = roundtrip({ "café" => "\xff\x00".b }).first

      assert_equal "café", key
      assert_equal Encoding::UTF_8, key.encoding
      assert_equal [0xff, 0x00], value.bytes
      assert_equal Encoding::UTF_8, value.encoding
    end

    def test_tables_nest_as_deep_as_the_limit
      deepest = Restart::MAXIMUM_DEPTH.times.reduce(1) { |inner, _| [inner] }

      assert_equal deepest, roundtrip(deepest)
      error = assert_raises(TypeError) { Restart.dup.__send__(:keep, [deepest]) }
      assert_includes error.message, Restart::MAXIMUM_DEPTH.to_s
    end

    def test_what_the_queue_cannot_carry_is_refused
      [::Object.new, -> {}, 1..2, Complex(1, 2), [::Object.new], { a: -> {} }, { ::Object.new => 1 }].each do |value|
        error = assert_raises(TypeError) { Restart.dup.__send__(:keep, value) }
        assert_match(/Object|Proc|Range|Complex/, error.message)
      end
    end

    def test_a_table_that_holds_itself_is_refused_and_a_shared_one_crosses
      cycle = [1]
      cycle << { again: cycle }
      error = assert_raises(TypeError) { Restart.dup.__send__(:keep, cycle) }

      assert_equal "Cycle detected in table", error.message

      shared = [1]

      assert_equal [[1.0], [1.0]], roundtrip([shared, shared])
    end

    def test_asking_to_restart_with_what_cannot_cross_raises_before_the_game_ends
      assert_raises(TypeError) { Restart.dup.__send__(:keep, [::Object.new]) }
    end

    def test_text_that_holds_no_value_is_refused
      ["", "nil:nil:", "number:12", "table:(nil:", "table:(nil:;nil:)", "table:(string:61,nil: "].each do |text|
        error = assert_raises(ArgumentError, text) { Restart::Text.parse(text) }
        assert_equal "not a restart value", error.message
      end
    end

    # A game may restart, or a test run a game, more than once in a process.
    # Each run's exit procs run as it ends, the last one first, and one that
    # raises is printed and keeps none of the others from running.
    def test_each_run_runs_its_exit_procs_even_past_one_that_raises
      2.times do
        ran = []
        status = nil
        _out, err = capture_io do
          status = Restart.__send__(:in_process, -> {}) do
            at_exit { ran << :first }
            at_exit { raise "an exit proc failed" }
            at_exit { ran << :last }
            3
          end
        end

        assert_equal [3, %i[last first]], [status, ran]
        assert_includes err, "an exit proc failed"
      end
    end

    def test_at_exit_with_no_block_raises_in_a_run_as_ruby_does
      Restart.__send__(:in_process, -> {}) do
        assert_raises(ArgumentError) { at_exit }
        0
      end
    end

    # Ruby lets no other Ractor register an exit proc, and says so as it
    # would without Lota, which asks for the run's procs on the main one alone.
    def test_only_the_main_ractors_exit_procs_are_the_runs
      Restart.__send__(:in_process, -> {}) do
        assert_kind_of Array, Restart.__send__(:exit_procs, Ractor.main)
        assert_nil Restart.__send__(:exit_procs, ::Object.new)
        0
      end
    end
  end
end
