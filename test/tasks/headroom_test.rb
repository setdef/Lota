# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/headroom"

# Headroom tells a computer whose other work left the checks too little of
# it from one that gave them nearly all.
class HeadroomTest < Minitest::Test
  def headroom(processor: 0.98, processes: 10) = Headroom.new(processor:, processes:, most: 10)

  def test_a_computer_that_gives_the_checks_nearly_all_of_it_has_enough
    assert_predicate headroom, :enough?
    assert_predicate headroom(processor: 0.8, processes: 8), :enough?
  end

  def test_a_computer_whose_processor_other_work_takes_doesnt
    refute_predicate headroom(processor: 0.6), :enough?
  end

  # Free memory, or LOTA_JOBS, can keep most of the cores without a test
  # process while nothing else computes.
  def test_a_computer_with_memory_for_few_test_processes_doesnt
    refute_predicate headroom(processes: 3), :enough?
  end

  # The checks pass with little more than half of the processes, so a check
  # that runs out of time there has become slow.
  def test_a_computer_with_memory_for_half_of_the_test_processes_has_enough
    assert_predicate headroom(processes: 5), :enough?
  end

  def test_it_says_what_was_left
    assert_equal "left the checks 41% of its processor time", headroom(processor: 0.412).to_s
    assert_equal "left the checks 98% of its processor time, and memory for 3 of the 10 test processes its cores can run",
      headroom(processes: 3).to_s
  end
end
