# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "dropped_wrappers"
require_relative "../engine_helper"

module Lota
  # The memory rule (doc/contributors/design/engine.md;
  # ext/lota/native/binding.hpp): a Ruby wrapper retains its engine object when
  # created and releases it when Ruby's garbage collector frees the wrapper.
  # LotaNativeTest::Counted is a love::Object that counts its own constructions
  # and destructions.
  class MemoryTest < Minitest::Test
    include NativeHelper
    include DroppedWrappers

    Counted = LotaNativeTest::Counted

    # Each test counts only the Counted objects it makes.
    def setup
      @generation = Counted.begin_generation
    end

    def teardown
      LotaNativeTest.drop
      LotaNativeTest.forget_observed
    end

    def live
      Counted.constructions - Counted.destructions
    end

    # Every object the collector freed the wrapper of is destroyed, and every
    # object not destroyed still has its wrapper (NativeHelper#live_wrappers):
    # a leak would leave objects with no wrapper, and a double release would
    # destroy objects whose wrappers live. Each survivor needs a stale word of
    # its own on some stack (DroppedWrappers), so there are only ever a few.
    def test_a_million_dropped_wrappers_free_a_million_objects
      on_a_finished_thread { 1_000_000.times { Counted.new } }
      collect_garbage
      survivors = live_wrappers(Counted, @generation)

      assert_equal 1_000_000, Counted.constructions
      assert_equal 1_000_000 - survivors, Counted.destructions, "#{survivors} wrappers alive"
      assert_operator survivors, :<, 100
      assert_nothing_holds(live_addresses(Counted, @generation))
    end

    def test_a_constructed_wrapper_adopts_the_only_reference
      counted = Counted.new

      assert_equal 1, counted.reference_count
    end

    def test_an_object_lives_while_its_wrapper_does
      counted = Counted.new
      collect_garbage

      assert_equal 1, live
      assert_equal 1, counted.reference_count
    end

    # C++ holds a new Counted that no Ruby wrapper does.
    def hold_new_counted
      on_a_finished_thread { LotaNativeTest.hold(Counted.new) }
      collect_garbage
    end

    def test_wrapping_a_pointer_cpp_keeps_retains_it_until_collected
      hold_new_counted
      assert_held_references(1)

      on_a_finished_thread do
        wrappers = Array.new(1000) { LotaNativeTest.held }
        assert_equal 1001, LotaNativeTest.held_reference_count
        assert_equal 1001, wrappers.last.reference_count
      end
      collect_garbage
      assert_held_references(1)
    end

    def test_wrapping_a_reference_cpp_keeps_retains_it_until_collected
      hold_new_counted
      on_a_finished_thread do
        wrappers = Array.new(10) { LotaNativeTest.held_reference }
        assert_equal 11, LotaNativeTest.held_reference_count
        assert_equal 11, wrappers.last.reference_count
      end
      collect_garbage
      assert_held_references(1)
    end

    def test_cpp_can_outlive_the_wrapper_that_created_the_object
      hold_new_counted

      assert_held_references(1)
      assert_equal 1, live

      LotaNativeTest.drop
      assert_equal live_wrappers(Counted, @generation), live
    end

    def test_a_random_generator_is_retained_while_ruby_holds_it_and_released_after_gc
      on_a_finished_thread do
        generator = Native::RandomGenerator.new
        LotaNativeTest.hold_random_generator(generator)
        assert_equal 2, LotaNativeTest.held_reference_count
      end

      collect_garbage
      assert_held_references(1)
    end

    def test_holding_a_random_generator_needs_one
      error = assert_raises(ArgumentError) { LotaNativeTest.hold_random_generator(::Object.new) }
      assert_equal "expected a Lota::Native::RandomGenerator", error.message
    end

    PNG = File.binread(File.join(ROOT, "vendor/love/testing/output/expected/love.test.graphics.clear-1.png"))

    # LotaNativeTest observes each object; once Ruby frees the wrappers, the
    # observer's reference is the only one left. The block runs with the
    # collector off, so only the collection this runs frees them. A major
    # collection marks incrementally while the program allocates, and does
    # not mark what is allocated meanwhile, so one that began before the
    # block could end in it and free the wrappers the block had dropped by
    # then, with GC.count unchanged; GC.disable first finishes a collection
    # in progress (gc.c, rb_gc_disable, which calls gc_rest).
    def assert_released_once_collected(count)
      begin
        GC.disable
        yield
      ensure
        GC.enable
      end
      assert_equal [2] * count, LotaNativeTest.observed_reference_counts
      collect_garbage

      assert_observed_references([1] * count)
    end

    def test_a_thousand_dropped_textures_are_released
      EngineHelper.open_window
      assert_released_once_collected(1000) do
        on_a_finished_fiber { 1000.times { LotaNativeTest.observe_texture(Lota::Graphics::Canvas.new(4, 4).__send__(:native)) } }
      end
    end

    def test_the_texture_drawn_into_is_also_held_by_the_engine
      EngineHelper.open_window
      on_a_finished_fiber do
        texture = Lota::Graphics::Canvas.new(4, 4)
        LotaNativeTest.observe_texture(texture.__send__(:native))
        Lota::Graphics.canvas = texture
      end
      collect_garbage
      assert_observed_references([2])

      Lota::Graphics.canvas = nil
      assert_observed_references([1])
    end

    def test_dropped_image_data_read_back_from_a_texture_is_released
      EngineHelper.open_window
      texture = Lota::Graphics::Canvas.new(4, 4)
      assert_released_once_collected(100) do
        on_a_finished_fiber do
          100.times { LotaNativeTest.observe_image_data(Lota::Graphics.readback_texture(texture).__send__(:native)) }
        end
      end
    end

    def test_dropped_decoded_image_data_and_file_data_are_released
      Native::Image.open
      assert_released_once_collected(200) do
        on_a_finished_thread do
          100.times do
            file_data = Lota::Filesystem.new_file_data(PNG, "clear-1.png").first
            LotaNativeTest.observe_file_data(file_data.__send__(:native))
            LotaNativeTest.observe_image_data(Lota::Image::ImageData.new(file_data).__send__(:native))
          end
        end
      end
    end

    # LotaNativeTest.keep_on_stack keeps the wrapper in a word of its C frame
    # alone, as a word that earlier work left on the stack would.
    def test_a_wrapper_only_a_stale_word_keeps_is_not_a_leak
      hold_new_counted

      LotaNativeTest.keep_on_stack(-> { LotaNativeTest.held }) do
        collect_garbage
        assert_equal 2, LotaNativeTest.held_reference_count
        assert_held_references(1)
      end
    end

    # A word on another Fiber's stack is as stale as one on this stack. It can
    # hold any object's address, so here it keeps an Array with the wrapper in
    # it.
    def test_a_wrapper_only_a_stale_word_on_another_fibers_stack_keeps_is_not_a_leak
      hold_new_counted
      other = Fiber.new do
        LotaNativeTest.keep_on_stack(-> { [LotaNativeTest.held] }) { Fiber.yield }
      end
      other.resume
      collect_garbage

      assert_equal 2, LotaNativeTest.held_reference_count
      assert_held_references(1)
      assert_nothing_holds(live_addresses(Counted, @generation))
    ensure
      other&.resume
    end

    def test_a_wrapper_only_a_stale_word_on_another_threads_stack_keeps_is_not_a_leak
      hold_new_counted
      kept = ::Thread::Queue.new
      release = ::Thread::Queue.new
      other = ::Thread.new do
        LotaNativeTest.keep_on_stack(-> { LotaNativeTest.held }) do
          kept << true
          release.pop
        end
      end
      kept.pop
      collect_garbage

      assert_equal 2, LotaNativeTest.held_reference_count
      assert_held_references(1)
      assert_nothing_holds(live_addresses(Counted, @generation))
    ensure
      release << true
      other&.join
    end

    def test_a_wrapper_ruby_keeps_is_a_leak_and_the_failure_says_what_keeps_it
      hold_new_counted
      kept = []
      on_a_finished_fiber { kept << LotaNativeTest.held }
      collect_garbage

      failure = assert_raises(Minitest::Assertion) { assert_held_references(1) }
      assert_match(/object 0: 2 references, expected 1; 1 x wrapper alive, held by root .*DATA LotaNativeTest::Counted/,
        failure.message)
      assert_raises(Minitest::Assertion) { assert_nothing_holds(live_addresses(Counted, @generation)) }
    end

    def test_a_reference_cpp_keeps_is_a_leak_and_the_failure_says_no_wrapper_is_alive
      hold_new_counted

      failure = assert_raises(Minitest::Assertion) { assert_held_references(0) }
      assert_match(/object 0: 1 references, expected 0; no wrapper alive/, failure.message)
    end

    def test_observing_needs_the_named_class
      error = assert_raises(ArgumentError) { LotaNativeTest.observe_texture(Native::RandomGenerator.new) }
      assert_equal "expected a Lota::Native::Texture", error.message
    end
  end
end
