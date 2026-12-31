# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

module Lota
  # doc/contributors/design/engine.md: Ruby's garbage collector frees a wrapper on
  # whichever thread triggered the collection, but objects of love.graphics and
  # love.window are released only on the main thread. A wrapper of one freed
  # elsewhere hands its reference to a queue, which the main thread drains
  # (ext/lota/native/binding.hpp, ReleaseQueue).
  #
  # LotaNativeTest::Confined is a love::Object released on the main thread,
  # as a Texture is, in the test-only bundle with its own queue; it records
  # which thread destroyed it.
  class ReleaseQueueTest < Minitest::Test
    include NativeHelper

    Confined = LotaNativeTest::Confined
    Counted = LotaNativeTest::Counted

    # Garbage earlier tests left behind is freed here, on the main thread.
    # A wrapper can outlive this collection while a stale word on a machine
    # stack holds its address (NativeHelper#live_wrappers); once the word is
    # gone, the test's own collection off the main thread would free it
    # into a queue the test counts. So each test holds every wrapper still
    # alive until it ends, and each queue holds only what the test itself
    # freed.
    def setup
      EngineHelper.open_window
      collect_garbage
      @survivors = engine_wrappers
      Confined.drain_release_queue
      Native.drain_release_queue
      @generation = Counted.begin_generation
    end

    def teardown
      LotaNativeTest.forget_observed
      LotaNativeTest.drop
    end

    # How many objects each test makes. Ruby's collector can keep any one of
    # them alive (NativeHelper#live_wrappers), which leaves the others to show
    # where they went.
    COPIES = 10

    # What became of the objects a test made: how many wait in the queue, how
    # many had their wrapper's reference let go, and how many wrappers are
    # still alive. A lost release leaves an object in none of the three.
    class Fate < ::Data.define(:made, :queued, :destroyed, :alive)
      def accounted_for? = made == queued + destroyed + alive

      # What is left of it once the main thread drains the queue.
      def drained = with(queued: 0, destroyed: destroyed + queued)

      def to_s = "of #{made} objects made, #{queued} queued, #{destroyed} destroyed, #{alive} still alive"
    end

    # The Fate of the test extension's objects of +klass+.
    def fate(klass = Confined)
      Fate.new(made: Counted.constructions, queued: Confined.queued_releases, destroyed: Counted.destructions,
        alive: live_wrappers(klass, @generation))
    end

    # The Fate of the engine's objects that LotaNativeTest observes, whose
    # wrappers are of the class +name+ in Lota::Native. The observer holds a
    # reference of its own, the only one left once the wrapper's is let go.
    def observed_fate(name)
      klass = Native.const_get(name)
      counts = LotaNativeTest.observed_reference_counts
      Fate.new(made: counts.size, queued: Native.queued_releases, destroyed: counts.count(1),
        alive: ObjectSpace.each_object(klass).count - @survivors.count { |wrapper| wrapper.is_a?(klass) })
    end

    # Makes COPIES objects with the block, frees them off the main thread, and
    # returns what +count+ answers before the collector is on again.
    def free_off_the_main_thread(count, copies: COPIES, &make)
      collect_garbage_off_the_main_thread(count) { on_a_finished_fiber { copies.times(&make) } }
    end

    # Asserts that each object waits in the queue but for a few survivors, and
    # that none was destroyed or lost.
    def assert_waiting(fate, copies: COPIES, survivors: COPIES - 1)
      assert_equal copies, fate.made, fate.to_s
      assert_predicate fate, :accounted_for?, fate.to_s
      assert_equal 0, fate.destroyed, fate.to_s
      assert_operator fate.alive, :<=, survivors, fate.to_s
    end

    # Asserts that no object ever waited, and that each but a few survivors
    # was destroyed.
    def assert_destroyed_at_once(fate)
      assert_equal COPIES, fate.made, fate.to_s
      assert_predicate fate, :accounted_for?, fate.to_s
      assert_equal 0, fate.queued, fate.to_s
      assert_operator fate.alive, :<, COPIES, fate.to_s
    end

    def test_objects_freed_off_the_main_thread_wait_for_the_main_thread
      before, drained, after = free_off_the_main_thread(-> { [fate, Confined.drain_release_queue, fate] }) { Confined.new }

      assert_waiting before
      assert_equal before.queued, drained, before.to_s
      assert_equal before.drained, after
      assert_equal 0, Confined.off_main_thread_destructions
    end

    def test_ten_thousand_objects_freed_off_the_main_thread_are_all_released_on_it
      before, drained, after = free_off_the_main_thread(-> { [fate, Confined.drain_release_queue, fate] },
        copies: 10_000) { Confined.new }

      assert_waiting before, copies: 10_000, survivors: 99
      assert_equal before.queued, drained, before.to_s
      assert_equal before.drained, after
      assert_equal 0, Confined.off_main_thread_destructions
    end

    def test_objects_freed_on_the_main_thread_are_released_at_once
      on_a_finished_fiber { COPIES.times { Confined.new } }
      collect_garbage

      assert_destroyed_at_once fate
      assert_equal 0, Confined.off_main_thread_destructions
    end

    # Only main-thread modules wait: a Counted stands for love.math's
    # RandomGenerator, which LÖVE's threads may use.
    def test_other_objects_are_released_where_they_are_freed
      assert_destroyed_at_once(free_off_the_main_thread(-> { fate(Counted) }) { Counted.new })
    end

    def test_draining_an_empty_queue_releases_nothing
      assert_equal 0, Confined.drain_release_queue
    end

    def test_a_failed_drain_off_the_main_thread_keeps_the_queue
      refused = nil
      drain = lambda do
        refused = ::Thread.new do
          Confined.drain_release_queue
        rescue ThreadError => e
          e
        end.value
        fate
      end
      after = free_off_the_main_thread(drain) { Confined.new }

      assert_instance_of ThreadError, refused
      assert_waiting after
    end

    # Asserts that the engine's objects the block makes and observes, whose
    # wrappers are of the class +name+, wait in Lota::Native's queue, and that
    # the main thread's drain lets go of each.
    def assert_released_on_the_main_thread(name, &)
      count = -> { [observed_fate(name), Native.drain_release_queue, observed_fate(name)] }
      before, drained, after = free_off_the_main_thread(count, &)

      assert_waiting before
      assert_equal before.queued, drained, before.to_s
      assert_equal before.drained, after
    end

    # A real Texture, made by Canvas.new: LotaNativeTest observes the
    # engine's Texture, so its reference count shows when Lota::Native lets
    # go of it.
    def test_textures_freed_off_the_main_thread_are_released_on_the_main_thread
      assert_released_on_the_main_thread("Texture") do
        LotaNativeTest.observe_texture(Lota::Graphics::Canvas.new(16, 16).__send__(:native))
      end
    end

    # A real Font, made by Font.new, waits for the main thread as a Texture
    # does: love.graphics runs only there.
    def test_fonts_freed_off_the_main_thread_are_released_on_the_main_thread
      assert_released_on_the_main_thread("Graphics::Font") do
        LotaNativeTest.observe_font(Lota::Graphics::Font.new(8).__send__(:native))
      end
    end

    # A TextBatch is a love.graphics object too: freed off the main thread, it
    # waits in the queue as a Font does.
    def test_text_batches_freed_off_the_main_thread_are_released_on_the_main_thread
      font = Lota::Graphics::Font.new(8)
      assert_released_on_the_main_thread("TextBatch") do
        LotaNativeTest.observe_text_batch(Lota::Graphics::TextBatch.new(font).__send__(:native))
      end
    end

    # love.image may run on any thread, so its objects need no queue.
    def test_image_data_freed_off_the_main_thread_are_released_at_once
      texture = Lota::Graphics::Canvas.new(16, 16)
      after = free_off_the_main_thread(-> { observed_fate("ImageData") }) do
        LotaNativeTest.observe_image_data(Lota::Graphics.readback_texture(texture).__send__(:native))
      end

      assert_destroyed_at_once after
    end
  end
end
