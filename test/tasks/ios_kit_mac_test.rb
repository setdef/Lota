# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../ipad/simulator"
require "rbconfig"

# The programs and processes that the iOS kit's Simulator runs go through
# (KitSimulator::Mac), with Ruby standing in for the Mac's programs.
class IosKitMacTest < Minitest::Test
  include TreeHelper

  # A Process whose kill raises +error+, or only notes its signal.
  class Kills
    attr_reader :calls

    def initialize(error = nil)
      @error = error
      @calls = []
    end

    def kill(signal, pid)
      raise @error if @error

      @calls << [:kill, signal, pid]
    end

    def wait(pid) = @calls << [:wait, pid]
  end

  def mac = @mac ||= KitSimulator::Mac.new

  def ruby(code) = [RbConfig.ruby, "-e", code]

  def test_a_command_answers_with_what_it_prints_and_one_that_fails_raises
    assert_equal "hi", mac.capture(*ruby("print 'hi'"))
    error = assert_raises(RuntimeError) { mac.capture(*ruby("exit 1")) }
    assert_includes error.message, "failed"
  end

  def test_a_command_may_be_tried_with_an_environment_of_its_own
    output, status = mac.try({ "KIT_TRY" => "yes" }, *ruby("print ENV['KIT_TRY']; exit 1"))

    assert_equal ["yes", false], [output, status.success?]
  end

  def test_output_holds_both_streams
    assert_equal "ab", mac.output(*ruby("$stdout.sync = true; print 'a'; $stderr.print 'b'"))
  end

  def test_a_command_run_writes_where_it_is_told
    in_tree do |dir|
      assert mac.run(ruby("print 'x'"), out: File.join(dir, "out"))
      assert_equal "x", File.read(File.join(dir, "out"))
    end
  end

  def test_a_process_started_is_done_once_it_ends
    passed = mac.start(ruby("exit 0"))
    failed = mac.start(ruby("exit 1"))
    deadline = mac.now + 30
    mac.pause 0.01 until (mac.done?(passed) && mac.done?(failed)) || mac.now > deadline

    assert mac.done?(passed), "an ended process stays done"
    assert_equal [true, false], [mac.succeeded?(passed), mac.succeeded?(failed)]
  end

  def test_a_process_that_still_runs_is_not_done
    reader, writer = IO.pipe
    pid = mac.start(ruby("$stdin.read"), in: reader)

    refute mac.done?(pid)
  ensure
    writer.close
    reader.close
    Process.wait(pid)
  end

  def test_a_process_is_stopped_and_waited_for
    process = Kills.new

    KitSimulator::Mac.new(process:).stop(7)

    assert_equal [[:kill, "TERM", 7], [:wait, 7]], process.calls
  end

  def test_an_app_runs_while_a_signal_would_reach_it
    { nil => true, Errno::ESRCH => false, Errno::EPERM => true }.each do |error, running|
      assert_equal running, KitSimulator::Mac.new(process: Kills.new(error)).running?(7), error.inspect
    end
  end
end
