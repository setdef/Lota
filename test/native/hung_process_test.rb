# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

# A test that starts a process and finds it still running past its time
# says where it hung before it kills it: the process and those it started,
# as ps lists them, and a stack sample of each, where the system has a
# tool for one. A hang that shows on one runner alone then names its
# cause in the run that shows it.
class HungProcessTest < Minitest::Test
  include NativeHelper

  # How long the test waits for the process to be reported and killed: past
  # the listing and the samples, which run at once, each taking all the time
  # it is given. The limit under test is then the only one a slow sampler
  # meets, and one that never ends fails this test with a report that says
  # so, long before the gate would end the lane.
  DEADLINE = 3 * NativeHelper::HungProcess::TOOL_TIMEOUT

  # How long the grandchild sleeps. While it lives it holds the output
  # open, so a kill that missed it leaves the output open past DEADLINE. It
  # ends by itself, should the test be ended before it can kill it.
  SLEEP = 2 * DEADLINE

  # A Ruby that starts a grandchild, Ruby sleeping, writing to its own
  # output, prints both their ids, and sleeps.
  HANGS = <<~RUBY
    require "lota/native"
    require "lota_native_test"
    variables = ENV.map { |name, value| "\#{name}=\#{value}" }
    grandchild = LotaNativeTest.spawn([RbConfig.ruby, "-e", "sleep #{SLEEP}", "hung-grandchild"], 1, variables)
    puts Process.pid, grandchild
    $stdout.flush
    sleep
  RUBY

  def test_a_process_past_its_time_says_where_it_hung_and_is_killed_with_what_it_started
    skip "Windows has no ps, and no stack sampler" if TestHome::WINDOWS

    test_extension = File.dirname(loaded("lota_native_test"))
    ids = []
    run = Thread.new do
      # The process has all the time it takes to start, and is past its
      # time only once it has said what it started.
      ruby_of_its_own("-I#{test_extension}", "-e", HANGS, timeout: 2) do |reader|
        2.times { ids << Integer(reader.gets) }
      end
    end
    assert run.join(DEADLINE), "the process and what it started are killed, so the output closes"
    output, status = run.value

    child, grandchild = ids
    assert_match(/^--- processes \(ps\) ---\n.*PID/, output)
    assert_match(/^ *#{child} .*-e/, output, "ps lists the child")
    assert_match(/^ *#{grandchild} .*hung-grandchild/, output, "ps lists what it started")
    [child, grandchild].each { |pid| assert_match(/^--- stack of #{pid}: /, output) }
    assert_match(/Call graph:/, output, "sample's report") unless TestHome::LINUX
    assert_match(/\(killed after 2 seconds\)\n\z/, output)
    assert_equal "KILL", Signal.signame(status.termsig)
  ensure
    kill(ids) if run&.alive?
  end

  def test_a_tool_past_its_time_is_killed_and_the_report_says_so
    ok, output = NativeHelper::HungProcess.run([RbConfig.ruby, "-e", "sleep"], timeout: 1)

    refute ok
    assert_match(/\(killed: it ran past its time limit of 1 s\)\n\z/, output)
  end

  # Ends what a failed test left running.
  private def kill(ids)
    ids.each do |id|
      Process.kill(:KILL, id)
    rescue Errno::ESRCH
      nil
    end
  end
end
