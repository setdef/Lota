# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "shared_state"

# Fails a test that changes what every test of its process shares, such as
# the window's size, and doesn't put it back. Otherwise a test that runs
# after it fails, and only when the random order puts it there.
#
# A test may also end with the state that the tests share (share), so one
# that puts right what another left passes, and only the one that left it
# fails.
module LeftState
  # Tells a process that it runs one test alone (test/own_process.rb), which
  # can leave what it likes.
  ALONE = "LOTA_TEST_ALONE"

  # What a part of the state reads as while it isn't there.
  ABSENT = "not there"

  # Makes the engine as it is now, and the environment as it was at the
  # first call, the state that the tests share. The test helper calls it
  # before any test runs, and EngineHelper once it opens the engine for
  # them all.
  def self.share
    @shared = (@shared || SharedState.environment).merge(SharedState.engine)
  end

  # What +after+ has other than +before+ and other than the tests share, a
  # line for each.
  def self.changes(before, after)
    (before.keys | after.keys).filter_map do |name|
      was, is = [before, after].map { |state| state.fetch(name, ABSENT) }
      "#{name} was #{was.inspect}, and is #{is.inspect}" unless [was, @shared.fetch(name, ABSENT)].include?(is)
    end
  end

  # Runs around each test, outside its setup and teardown.
  module Check
    def before_setup
      @state_found = SharedState.read
      super
    end

    def after_teardown
      super
      return if ENV.key?(ALONE)

      changes = LeftState.changes(@state_found, SharedState.read)
      return if changes.empty?

      # Minitest reports a test with a skip first as skipped.
      failures.clear if skipped?
      flunk "This test left what the tests after it share changed. Put it back, or run the test in a process of its " \
        "own (OwnProcess):\n#{changes.join("\n")}"
    end
  end
end
