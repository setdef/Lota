# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

# Ractors other than the main one reach the engine as LÖVE's threads do
# (ADR 007; doc/contributors/design/engine.md, "Threads and Ractors"):
# every module but those Lota keeps on the main Ractor answers there, and
# graphics and window raise ThreadError, as on any thread but the main
# one. Each test runs its script in a Ruby of its own
# (NativeHelper#ruby_of_its_own), under rake test:native under the
# sanitizers, and compares what the script prints.
class RactorTest < Minitest::Test
  include NativeHelper

  # Opens the modules a script uses, without a window, and turns off
  # Ruby's warning that Ractors are experimental.
  SETUP = <<~RUBY
    require "lota"
    Warning[:experimental] = false
    module Lota
      Native::Filesystem.open
      Native::Filesystem.init($PROGRAM_NAME)
      %i[Data Timer Event Math Physics Image Sound].each { |name| Native.const_get(name).open }
    end
    $stdout.sync = true
  RUBY

  def run_script(script, timeout: 120)
    output, status = ruby_of_its_own("-e", SETUP + script, timeout:)
    assert_predicate status, :success?, output
    output
  end

  # A Ractor uses the modules LÖVE lets a thread use: the math module's
  # generator, a Transform, a FileData, the timer, and a World that steps
  # and calls back a contact callback the engine holds as a root of Ruby's
  # collector, made from that Ractor and kept through a collection.
  def test_the_modules_loves_threads_may_use_answer_in_another_ractor
    output = run_script(<<~RUBY)
      module Lota
        p(Ractor.new do
          world = Lota::Physics::World.new(0, 10)
          body = Lota::Physics::Body.new(world, 0, 0, :dynamic)
          Lota::Physics::CircleShape.new(body, 1)
          Lota::Physics::Body.new(world, 0, 3, :static).then { |ground| Lota::Physics::RectangleShape.new(ground, 10, 1) }
          touched = []
          world.callbacks = ->(*) { touched << :begin }, nil, nil, nil
          GC.start
          60.times { world.update(1.0 / 60) }
          [Native::Math.random_generator.object_type,
            Lota::Math::Transform.new.translate(2, 3).transform_point(1, 1),
            Lota::Filesystem.new_file_data("abc", "a.txt").first.string,
            Lota::Timer.time.class, body.y > 0, touched.first]
        end.value)
      end
    RUBY

    assert_equal %(["RandomGenerator", [3.0, 4.0], "abc", Float, true, :begin]\n), output
  end

  # LÖVE keeps love.graphics and love.window off its threads
  # (vendor/love/src/modules/thread/LuaThread.cpp:71-73): in another
  # Ractor, which runs on a thread of its own, their functions raise
  # ThreadError, as on any thread but the main one. Every other module
  # answers there, as keyboard does, which LÖVE lets a thread load.
  def test_graphics_and_window_stay_on_the_main_thread
    output = run_script(<<~RUBY)
      module Lota
        Ractor.new do
          [-> { Native::Graphics.open? }, -> { Native::Window.open },
            -> { Native::Keyboard.open? }].map do |call|
            call.call
            :called
          rescue ThreadError => e
            [e.class.name, e.message]
          end
        end.value.each { |result| p result }
      end
    RUBY

    assert_equal <<~OUTPUT, output
      ["ThreadError", "Lota::Graphics runs only on the main thread"]
      ["ThreadError", "Lota::Window runs only on the main thread"]
      :called
    OUTPUT
  end

  # Each Ractor keeps the wrappers of the engine objects it reads: one for
  # each object while it lives, as on the main Ractor, so the math module's
  # generator read twice is one Ruby object in a Ractor, and another one,
  # never the main Ractor's, which Ractors may not share. Ractors that wrap
  # objects at once, and collect them, leave every map whole, and the
  # roots Rice keeps for the values it holds too, which Ruby 4.1 keeps for
  # each Ractor (doc/contributors/design/engine.md).
  def test_each_ractor_has_one_wrapper_of_its_own_for_each_object
    output = run_script(<<~RUBY)
      module Lota
        main = Native::Math.random_generator
        first, again, frozen = Ractor.new do
          generator = Native::Math.random_generator
          [generator.object_id, generator.equal?(Native::Math.random_generator), generator.frozen?]
        end.value
        p [first == main.object_id, again, frozen, main.equal?(Native::Math.random_generator)]
        p(4.times.map do
          Ractor.new do
            2000.times.count do |i|
              world = Native::Physics.new_world(0.0, 0.0, true)
              body = Native::Physics.new_body(world, 0.0, 0.0, "dynamic")
              GC.start if (i % 500).zero?
              !body.world.equal?(world)
            end
          end
        end.map(&:value))
      end
    RUBY

    assert_equal "[false, true, false, true]\n[0, 0, 0, 0]\n", output
  end

  # Lota::Timer.sleep lets go of its GVL, so a collection the main Ractor
  # starts while another Ractor sleeps, which waits for every Ractor that
  # holds its GVL, ends long before the sleep does.
  def test_a_sleeping_ractor_does_not_hold_up_the_collector
    output = run_script(<<~RUBY)
      port = Ractor::Port.new
      sleeper = Ractor.new(port) do |started|
        started << :sleeping
        Lota::Timer.sleep(1)
      end
      port.receive
      sleep 0.1
      start = Lota::Timer.time
      GC.start
      p Lota::Timer.time - start < 0.5
      sleeper.join
    RUBY

    assert_equal "true\n", output
  end

  # A Data crosses Ractors as the same engine object, as love.thread's
  # channels pass LÖVE's objects, through a carrier Ractors share
  # (Message.carry in lib/lota/thread/message.rb), and the other Ractor wraps it anew, so it reads
  # and changes the same bytes through a wrapper of its own.
  def test_a_data_crosses_ractors_as_itself
    output = run_script(<<~RUBY)
      module Lota
        module Thread
          data = Lota::Data::ByteData.new("hello")
          p Ractor.shareable?(data)
          p(Ractor.new(Ractor.make_shareable(Message.carry(data))) do |carried|
            theirs = Message.receive(carried)
            theirs.uint8 = 0, 106
            theirs.string
          end.value)
          p data.string
        end
      end
    RUBY

    assert_equal "false\n\"jello\"\n\"jello\"\n", output
  end

  # Two threads that hold one Data with perform_atomic take turns, and a
  # block that sleeps or collects garbage while the other waits ends: the
  # waiting thread waits without its GVL, which the holder needs to run
  # on in its own Ractor, and which a collection waits for in another.
  def test_perform_atomic_takes_turns_without_holding_up_the_holder
    output = run_script(<<~RUBY, timeout: 30)
      module Lota
        module Thread
          data = Lota::Data::ByteData.new(1)
          order = ::Thread::Queue.new
          holder = ::Thread.new do
            data.perform_atomic do
              order << :holding
              sleep 0.2
              GC.start
              order << :first
            end
          end
          order.pop
          waiter = ::Thread.new { data.perform_atomic { order << :second } }
          [holder, waiter].each(&:join)
          carried = Ractor.make_shareable(Message.carry(data))
          other = Ractor.new(carried) { |theirs| Message.receive(theirs).perform_atomic { :other } }
          data.perform_atomic { sleep 0.2; GC.start }
          p [order.pop, order.pop, other.value]
        end
      end
    RUBY

    assert_equal "[:first, :second, :other]\n", output
  end

  # Each call of a binding has arguments of its own, while another Ractor,
  # or another thread of the same one, calls it with others. Rice keeps the
  # value of an argument taken by reference with the binding, where the
  # second call changed the first's (ext/lota/native/arguments.hpp,
  # OwnedByCall), so a thread that asked for one channel got another. Each
  # call here waits until both have their arguments.
  def test_two_calls_of_one_binding_at_once_each_keep_their_own_arguments
    native_test = File.dirname(loaded("lota_native_test"))
    output, status = ruby_of_its_own("-I#{native_test}", "-e", <<~RUBY, timeout: 60)
      require "lota"
      require "lota_native_test"
      Warning[:experimental] = false
      theirs = Ractor.new { LotaNativeTest.read_with_another_call("their text", "their unit") }
      p [LotaNativeTest.read_with_another_call("our text", "our unit"), theirs.value]
      theirs = Thread.new { LotaNativeTest.read_with_another_call("their text") }
      p [LotaNativeTest.read_with_another_call("our text", 10.0), theirs.value]
    RUBY

    assert_predicate status, :success?, output
    assert_equal <<~OUTPUT, output
      ["our text our unit", "their text their unit"]
      ["our text 10", "their text nothing"]
    OUTPUT
  end
end
