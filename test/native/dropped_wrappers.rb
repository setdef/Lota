# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "heap_dump"

# Assertions about engine objects whose wrappers a test has dropped and
# collected. Include it beside NativeHelper.
#
# A dropped wrapper can outlive the collection because a stale word on a
# stack holds its address (HeapDump), and that is no leak of Lota's. Anything
# else that keeps a wrapper, and any reference C++ keeps, is one. So these
# assertions allow one more reference for each wrapper that nothing holds but
# the stacks and the other Fibers HeapDump doesn't follow, and no other.
module DroppedWrappers
  # A live wrapper, and how the heap reaches it: nil where HeapDump finds no
  # path.
  Survivor = Data.define(:engine_address, :path) do
    def held? = !path.nil?

    def to_s = held? ? "wrapper alive, held by #{path}" : "wrapper alive, kept by a stack or another Fiber"
  end

  # Asserts that the objects LotaNativeTest observes have the +expected+
  # reference counts, in the order they were observed.
  def assert_observed_references(expected)
    assert_references(expected, LotaNativeTest.observed_addresses) { LotaNativeTest.observed_reference_counts }
  end

  # Asserts that the object LotaNativeTest holds has +expected+ references.
  def assert_held_references(expected)
    assert_references([expected], [LotaNativeTest.held_address]) { [LotaNativeTest.held_reference_count] }
  end

  # Asserts that HeapDump finds nothing holding any live wrapper of the objects
  # at +addresses+.
  def assert_nothing_holds(addresses)
    held = survivors(addresses).select(&:held?)

    assert_empty held.map(&:to_s).uniq
  end

  # The engine addresses of the live wrappers of +klass+ from +generation+.
  def live_addresses(klass, generation)
    addresses = []
    on_a_finished_fiber do
      ObjectSpace.each_object(klass) do |wrapper|
        addresses << LotaNativeTest.engine_address(wrapper) if wrapper.generation == generation
      end
    end
    addresses
  end

  # Asserts that the reference counts the block reads, of the objects at
  # +addresses+, are +expected+. The collector stays off from the read to the
  # end of the search, so a wrapper counted here is still there to be found.
  private def assert_references(expected, addresses)
    GC.disable
    counts = yield
    return assert_equal(expected, counts) if counts == expected

    found = survivors(addresses).group_by(&:engine_address)
    allowed = expected.zip(addresses).map do |count, address|
      count + found.fetch(address, []).count { |survivor| !survivor.held? }
    end

    assert_equal allowed, counts, -> { describe_references(expected, counts, addresses, found) }
  ensure
    GC.enable
  end

  # The live wrappers of the engine objects at +addresses+. They are looked
  # for on a finished Fiber, so the search itself holds none of them.
  private def survivors(addresses)
    found = []
    wanted = addresses.to_h { |address| [address, true] }
    on_a_finished_fiber do
      engine_wrappers.each do |wrapper|
        next unless wrapper.respond_to?(:object_type) || wrapper.respond_to?(:reference_count)

        address = LotaNativeTest.engine_address(wrapper)
        found << [address, JSON.parse(ObjectSpace.dump(wrapper)).fetch("address")] if wanted[address]
      end
    end
    return [] if found.empty?

    heap = HeapDump.new
    found.map { |address, wrapper| Survivor.new(address, heap.path_to(wrapper)) }
  end

  # A line for each object whose count is not the one expected, saying
  # whether its wrapper is alive.
  private def describe_references(expected, counts, addresses, found)
    lines = counts.each_index.reject { |index| counts[index] == expected[index] }.map do |index|
      wrappers = found.fetch(addresses[index], []).map(&:to_s).tally.map { |text, times| "#{times} x #{text}" }
      "object #{index}: #{counts[index]} references, expected #{expected[index]}; " \
        "#{wrappers.empty? ? 'no wrapper alive' : wrappers.join(', ')}"
    end
    lines.first(10).join("\n")
  end
end
