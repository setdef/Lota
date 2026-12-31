# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../replaced_method"

module Lota
  module Thread
    # Does on the main Ractor what a thread's own Ractor does.
    module ::ThreadsRactorHere
      # The thread that ran +code+ with +arguments+.
      def run_here(code, arguments = [])
        thread = Lota::Thread::Thread.new(code)
        thread.__send__(:native).begin
        carried = [thread, arguments].map { |value| Ractor.make_shareable(Message.carry(value), copy: true) }
        assert_nil Body.enter(*carried)
        thread
      end
    end
  end
end

# What of Lota::Thread runs on the main thread too: Channels, the code a
# Thread finds, and how a thread's code ends. No test here makes a Ractor,
# since once a process has made one, ObjectSpace no longer finds the
# objects that other tests count. test/native/thread_module_test.rb runs
# threads, each test in a Ruby of its own.
class ThreadValuesTest < Minitest::Test
  include ThreadsRactorHere
  include ReplacedMethod

  POINTER = "a Fiddle::Pointer works on the main thread alone, so pass the Lota::Data that it points into"
  EXPECTED = "boolean, number, string, love type, or table expected"

  def setup
    EngineHelper.open_window
    @channel = Lota::Thread::Channel.new
  end

  # Takes away the message that a thread's error queues, which the default
  # Lota.threaderror would raise in a later test's frame.
  def teardown = Lota::Event.clear

  def test_a_channel_gives_values_back_in_order_and_nil_once_it_is_empty
    @channel.push("first")
    @channel.push(2.5)

    assert_equal [2, "first", 2], [@channel.count, @channel.peek, @channel.count]
    assert_equal ["first", 2.5, nil, nil], [@channel.pop, @channel.demand, @channel.pop, @channel.peek]
    assert_equal 0, @channel.count
  end

  def test_a_channel_carries_a_copy_that_its_receiver_may_change
    sent = { "names" => [+"Ada", { deep: +"Grace" }] }
    @channel.push(sent)
    sent["names"].first << "!"
    seen = @channel.peek
    received = @channel.pop
    [seen, received].each { |value| value["names"][1][:deep] << " H." and value["names"] << 3 }

    assert_equal({ "names" => ["Ada", { deep: "Grace H." }, 3] }, received)
    assert_equal({ "names" => ["Ada!", { deep: "Grace" }] }, sent)
    refute_same seen, received
  end

  # One engine object, whichever wrapper holds it.
  def test_a_channel_carries_an_engine_object_as_itself
    data = Lota::Data::ByteData.new("hello")
    @channel.push([data, { data => data }])
    alone, table = @channel.pop

    assert_equal [data.pointer.to_i] * 3, [alone, table.keys.first, table.values.first].map { |it| it.pointer.to_i }
    assert_instance_of Lota::Data::ByteData, alone
  end

  # wrap_Channel.cpp, w_Channel_supply and w_Channel_demand: a timeout in
  # seconds, as a number or text that reads as one.
  def test_a_wait_ends_with_its_timeout
    assert_equal [false, false], [@channel.supply(1, 0.01), @channel.supply(2, "0.01")]
    @channel.clear

    assert_equal [nil, nil], [@channel.demand(0.01), @channel.demand("0.01")]
  end

  def test_a_channel_knows_which_values_were_read
    id = @channel.push(1)
    later = @channel.push(2)
    @channel.pop

    assert_equal [true, false, true], [@channel.read?(id), @channel.read?(later), @channel.read?(id.to_s)]
  end

  def test_clear_empties_a_channel_and_returns_nil
    @channel.push(1)

    assert_nil @channel.clear
    assert_equal 0, @channel.count
  end

  def test_perform_atomic_yields_the_channel_and_the_arguments_and_lets_go_after_an_error
    assert_equal [@channel, 1, :two], @channel.perform_atomic(1, :two) { |*received| received }
    assert_raises(KeyError) { @channel.perform_atomic { raise KeyError } }
    assert_equal :free, @channel.perform_atomic { :free }
    assert_equal "no block given", assert_raises(ArgumentError) { @channel.perform_atomic }.message
  end

  def test_a_named_channel_is_the_same_by_its_name
    Lota::Thread.channel("lota thread values").push(1)

    assert_equal 1, Lota::Thread.channel("lota thread values").pop
    assert_nil Lota::Thread.channel("another").pop
  end

  def test_what_cannot_cross_is_refused_by_the_name_of_the_method_and_the_place_of_the_argument
    looped = [1].tap { |table| table << table << Lota::Data::ByteData.new("a").ffi_pointer }
    thread = Lota::Thread::Thread.new("nil\n")
    refused = {
      -> { @channel.push(looped) } => "#1 to 'push' (#{POINTER})",
      -> { @channel.supply({ looped => 1 }, 0) } => "#1 to 'supply' (#{POINTER})",
      -> { @channel.push(-> {}) } => "#1 to 'push' (#{EXPECTED})",
      -> { @channel.supply($stdout, 0) } => "#1 to 'supply' (#{EXPECTED})",
      -> { thread.start(1, looped) } => "#2 to 'start' (#{POINTER})",
      -> { @channel.push({ at: 1, pointer: looped }) } => "#1 to 'push' (#{POINTER})",
      -> { thread.start($stdout) } => "#1 to 'start' (boolean, number, string, love type, or flat table expected)",
    }

    refused.each { |call, why| assert_equal "bad argument #{why}", assert_raises(ArgumentError, &call).message }
    assert_equal [0, false], [@channel.count, thread.running?]
  end

  # luax_checkvariant (src/common/runtime.cpp:778-784). A frozen table is one
  # that Ractors share as it is.
  def test_a_table_that_holds_itself_is_refused_with_loves_message
    list = [1].tap { |table| table << { deep: table } }
    hash = {}.tap { |table| table[:deep] = [table] }
    frozen = [].tap { |table| (table << table).freeze }
    thread = Lota::Thread::Thread.new("nil\n")
    calls = [list, hash, frozen].flat_map { |table| [-> { @channel.push(table) }, -> { thread.start(table) }] }

    assert_equal ["Cycle detected in table"] * 6, calls.map { |call| assert_raises(RuntimeError, &call).message }
    assert_equal [0, false], [@channel.count, thread.running?]
  end

  def test_a_table_may_hold_another_one_twice
    point = [1, 2]
    @channel.push([point, { point => point }])

    assert_equal [[1, 2], { [1, 2] => [1, 2] }], @channel.pop
  end

  # wrap_ThreadModule.cpp, w_newThread: text with a line's end, or of 1024
  # bytes, is the code itself, and other text the name of its file.
  def test_a_threads_code_is_text_a_file_or_data
    long = "#" * 1024
    file_data, = Lota::Filesystem.new_file_data("1 + 1", "sum.rb")

    assert_equal ["@string", "1\n"], named_code("1\n")
    assert_equal ["@string", long], named_code(long)
    assert_equal ["@sum.rb", "1 + 1"], named_code(file_data)
    assert_equal ["Thread code", "2 + 2"], named_code(Lota::Data::ByteData.new("2 + 2"))
  end

  # Ruby names the file by its real path, so that a backtrace leads there:
  # the folder as LÖVE gives it, with Windows' separators there.
  def test_a_file_of_the_game_is_named_by_its_real_path
    path = File.join(TestHome.system_path(EngineHelper::CONF), "conf.rb")

    assert_equal ["@#{path}", File.read(path)], named_code("conf.rb")
    assert_equal ["@#{path}", File.read(path)], named_code(Lota::Filesystem.open_file("conf.rb", :r).first)
  end

  def test_what_is_no_code_is_refused
    assert_includes assert_raises(RuntimeError) { Lota::Thread::Thread.new(5) }.message, "5"
    assert_equal "wrong argument type Symbol (expected Lota::Data)",
      assert_raises(TypeError) { Lota::Thread::Thread.new(:five) }.message
  end

  # What a thread's Ractor does, done here on the main one.
  def test_a_threads_code_finds_its_arguments_and_its_end_is_known
    thread = run_here("Lota::Thread.channel('out').push([ARGV, ARGV.frozen?, __FILE__])\n", [1, "two"])

    assert_equal [[1, "two"], false, "string"], Lota::Thread.channel("out").pop
    assert_equal [false, nil], [thread.running?, thread.error]
  end

  # As in a file of the game's.
  def test_a_threads_code_finds_rubys_own_constants_and_none_of_lotas
    run_here("Lota::Thread.channel('out').push([Math.sqrt(4), Thread.name, defined?(Timer), defined?(Native)])\n")

    assert_equal [2.0, "Thread", nil, nil], Lota::Thread.channel("out").pop
  end

  def test_a_thread_whose_code_raises_ends_with_the_errors_text
    raised, broken = run_here("\nraise 'boom'\n"), run_here("def\n")

    assert_match(/\Astring:2:in .*: boom \(RuntimeError\)/, raised.error)
    assert_includes broken.error, "SyntaxError"
    refute raised.running? || broken.running?
  end

  # The thread that ran +code+ with +arguments+, and what Ruby was told as its
  # Ractor was made: the Ractor's name, and whether Ruby would warn. This
  # Ractor stands in for the one the thread would have.
  def start_here(code, *)
    told = nil
    here = lambda do |*values, name:, &body|
      told = [name, Warning[:experimental]]
      body.call(*values)
    end
    thread = Lota::Thread::Thread.new(code)
    replacing(Ractor, :new, here) { assert thread.start(*) }
    [thread, told]
  end

  # Ruby warns that Ractors are experimental, which a game's player reads.
  def test_a_thread_starts_under_its_name_and_without_a_warning
    was = Warning[:experimental]
    Warning[:experimental] = true
    thread, told = start_here("Lota::Thread.channel('out').push(ARGV)\n", 1, "two")

    assert_equal ["@string", false], told
    assert Warning[:experimental], "Ruby would no longer warn of the game's own Ractors"
    assert_equal [1, "two"], Lota::Thread.channel("out").pop
    refute_predicate thread, :running?
  ensure
    Warning[:experimental] = was
  end

  def test_a_started_thread_keeps_the_error_that_ended_it
    thread, = start_here("raise 'boom'\n")

    assert_match(/: boom \(RuntimeError\)/, thread.error)
  end

  # Otherwise Thread#wait would never return.
  def test_a_thread_whose_ractor_cannot_be_made_is_not_left_running
    thread = Lota::Thread::Thread.new("nil\n")
    replacing(Ractor, :new, -> (*, **) { raise ThreadError, "can't create Thread" }) do
      assert_raises(ThreadError) { thread.start }
    end

    refute_predicate thread, :running?
  end

  # Ruby's constants, of which the gems +waiting+ are yet to load.
  Constants = Struct.new(:waiting) do
    def autoload?(name) = waiting.include?(name) ? "#{name}.rb" : nil
    def const_get(name) = waiting.delete(name) || raise(NameError, "uninitialized constant #{name}")
  end

  # Ruby crashes when a thread's Ractor loads one of them (Body.load_decorations).
  def test_the_gems_that_decorate_an_error_load_before_a_threads_code_runs
    body = Lota::Thread.const_get(:Body)
    some, others = Constants.new(%i[ErrorHighlight SyntaxSuggest Timer]), Constants.new(%i[DidYouMean])
    [some, others].each { |names| body.__send__(:load_decorations, names:) }

    assert_equal [[:Timer], []], [some.waiting, others.waiting]

    steps = []
    replacing(body, :load_decorations, -> { steps << :gems }) do
      replacing(Ractor, :new, -> (*, **) { steps << :ractor }) { Lota::Thread::Thread.new("nil\n").start }
    end

    assert_equal %i[gems ractor], steps
  end

  # Its Ractor may do neither.
  def test_a_thread_that_starts_another_changes_no_setting_and_loads_no_gem
    body = Lota::Thread.const_get(:Body)
    names = Constants.new(%i[DidYouMean])
    body.__send__(:load_decorations, main: false, names:)
    was = Warning[:experimental]
    Warning[:experimental] = true

    assert(body.__send__(:quietly, main: false) { Warning[:experimental] })
    assert_equal [:DidYouMean], names.waiting
  ensure
    Warning[:experimental] = was
  end

  # A running thread doesn't start again.
  def test_a_thread_that_runs_is_not_started_twice
    thread = Lota::Thread::Thread.new("nil\n")
    thread.__send__(:native).begin

    assert_equal [true, false], [thread.running?, thread.start]
  ensure
    thread.__send__(:native).finish
  end

  private def named_code(code)
    native = Lota::Thread::Thread.new(code).__send__(:native)
    [native.name, native.code]
  end
end
