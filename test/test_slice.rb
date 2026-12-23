# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "minitest"

# Runs one slice of a test file's tests, so that several processes share a
# file that takes one of them too long (TestPool, tasks/test_pool.rb).
# Minitest picks tests by name alone.
class TestSlice < Module
  # Every test of this process whose place among its class's tests, by
  # name, falls to slice +number+ of +count+ runs, and no other.
  def self.install(number, count)
    Minitest::Runnable.singleton_class.prepend(new(number, count))
  end

  # The names among +names+ that slice +number+ of +count+ holds. Neighbors
  # by name, which often take as long as each other, go to different slices.
  def self.of(names, number, count)
    names.sort.each_slice(count).filter_map { |neighbors| neighbors[number - 1] }
  end

  def initialize(number, count)
    super()
    define_method(:filter_runnable_methods) do |options = {}|
      super(options) & TestSlice.of(runnable_methods, number, count)
    end
  end
end
