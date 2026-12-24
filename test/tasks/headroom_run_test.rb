# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/headroom"

# Headroom's measurement, with the processes that make it.
class HeadroomRunTest < Minitest::Test
  # Three measuring processes for each core get a third of it each at most.
  # A computer that does other work gives them less.
  def test_processes_that_compute_at_once_each_get_a_share_of_the_cores
    headroom = Headroom.measure(cores: 3 * Etc.nprocessors)

    assert_operator headroom.processor, :>, 0
    assert_operator headroom.processor, :<, 0.6
    refute_predicate headroom, :enough?
  end
end
