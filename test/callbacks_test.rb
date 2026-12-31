# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
require "rbs"

module Lota
  # Lota calls a game's callbacks as LÖVE's callbacks.lua does: only those
  # the game defined, with as many of LÖVE's arguments as each declares
  # (doc/contributors/design/game.md), through LÖVE's handler
  # for each event.
  class CallbacksTest < Minitest::Test
    include CallbackHelper

    SIG = File.expand_path("../sig/lota", __dir__)

    def test_an_undefined_callback_is_skipped
      assert_nil Callbacks.call(:update, 0.016)
    end

    def test_a_defined_callback_receives_the_arguments_and_returns_its_value
      define_callback(:update) { |dt| "updated by #{dt}" }

      assert_equal "updated by 0.016", Callbacks.call(:update, 0.016)
    end

    def test_a_callback_receives_only_the_arguments_it_declares
      received = nil
      define_callback(:keypressed) { |key| received = [key] }

      Callbacks.call(:keypressed, :escape, :escape, false)

      assert_equal [:escape], received
    end

    def test_a_callback_with_optional_parameters_receives_as_many_as_it_names
      received = nil
      define_callback(:keypressed) { |key, scancode = :none| received = [key, scancode] }

      Callbacks.call(:keypressed, :a, :q, true)

      assert_equal %i[a q], received
    end

    def test_a_callback_with_a_splat_receives_every_argument
      received = nil
      define_callback(:keypressed) { |*arguments| received = arguments }

      Callbacks.call(:keypressed, :a, :q, true)

      assert_equal [:a, :q, true], received
    end

    def test_a_callback_that_declares_none_receives_none
      calls = 0
      define_callback(:draw) { calls += 1 }

      Callbacks.call(:draw, :ignored)

      assert_equal 1, calls
    end

    # Lua gives nil for every parameter its caller left out.
    def test_a_callback_that_declares_more_than_love_passes_receives_nil_for_the_rest
      define_callback(:keyreleased) { |key, scancode, extra| [key, scancode, extra] }

      assert_equal [:a, :q, nil], Callbacks.call(:keyreleased, :a, :q)
    end

    # Lua has no defaults, so a default is the game's own Ruby.
    def test_an_optional_parameter_love_does_not_pass_keeps_its_default
      define_callback(:textinput) { |text, extra = :default| [text, extra] }

      assert_equal ["é", :default], Callbacks.call(:textinput, "é")
    end

    def test_a_required_parameter_after_an_optional_one_receives_nil
      define_callback(:textinput) { |text, extra = :default, last| [text, extra, last] }

      assert_equal ["é", :default, nil], Callbacks.call(:textinput, "é")
    end

    def test_a_callback_with_a_splat_receives_nil_for_parameters_love_does_not_pass
      define_callback(:keyreleased) { |key, scancode, extra, *rest| [key, scancode, extra, rest] }

      assert_equal [:a, :q, nil, []], Callbacks.call(:keyreleased, :a, :q)
    end

    # LÖVE passes no keywords.
    def test_a_keyword_parameter_keeps_its_default
      define_callback(:keypressed) { |key, mode: :default| [key, mode] }

      assert_equal %i[a default], Callbacks.call(:keypressed, :a, :q, false)
    end

    def test_a_required_keyword_parameter_raises_as_ruby_does
      define_callback(:keypressed) { |key, mode:| [key, mode] }

      error = assert_raises(ArgumentError) { Callbacks.call(:keypressed, :a, :q, false) }
      assert_equal "missing keyword: :mode", error.message
    end

    def test_a_callback_defined_with_def_is_called
      Lota.singleton_class.class_eval <<~RUBY, __FILE__, __LINE__ + 1
        def textinput(text)
          "typed \#{text}"
        end
      RUBY

      assert_equal "typed é", Callbacks.call(:textinput, "é")
    end

    # A Ruby method can return early, as a Lua callback can.
    def test_a_callback_can_return_early
      define_callback(:update) do |dt|
        next :paused if dt.zero?

        :moved
      end

      assert_equal :paused, Callbacks.call(:update, 0)
      assert_equal :moved, Callbacks.call(:update, 1)
    end

    # Game-state libraries wrap callbacks with prepend
    # (doc/contributors/design/game.md).
    def test_a_prepended_wrapper_receives_every_argument_and_calls_super
      calls = []
      define_callback(:keypressed) { |key| calls << [:game, key] }
      wrapper = Module.new do
        define_method(:keypressed) do |*arguments|
          calls << [:wrapper, *arguments]
          super(arguments.first)
        end
      end
      Lota.singleton_class.prepend(wrapper)

      Callbacks.call(:keypressed, :a, :a, false)

      assert_equal [[:wrapper, :a, :a, false], [:game, :a]], calls
    ensure
      wrapper&.remove_method(:keypressed)
    end

    # Lota's loop calls update and draw every frame, so a call to a callback
    # that takes LÖVE's arguments as they are allocates only the Array of
    # those arguments and the Method that shows whether the game has
    # redefined the callback since the last call.
    def test_calling_a_callback_again_allocates_only_its_arguments_and_its_method
      define_with_def("def update(dt) = dt", "def draw = :drawn")

      assert_allocates(2) { Callbacks.call(:update, 0.016) }
      assert_allocates(2) { Callbacks.call(:draw) }
    end

    # A callback the game redefines receives what its new definition
    # declares, and, called again, allocates only the Array of the arguments
    # it receives besides.
    def test_a_redefined_callback_receives_what_its_new_definition_declares
      define_with_def("def update(dt) = dt")
      Callbacks.call(:update, 0.016)
      define_with_def("def update(dt, extra) = extra.nil? ? dt : extra")

      assert_in_delta 0.016, Callbacks.call(:update, 0.016)
      assert_allocates(3) { Callbacks.call(:update, 0.016) }
    end

    def test_a_handler_passes_loves_arguments_to_its_callback
      received = nil
      define_callback(:keypressed) { |*arguments| received = arguments }

      Callbacks.handle(:keypressed, :a, :q, false, nil, nil, nil, nil, nil)

      assert_equal [:a, :q, false], received
    end

    def test_a_handler_passes_nil_for_arguments_the_message_lacks
      received = nil
      define_callback(:mousepressed) { |*arguments| received = arguments }

      Callbacks.handle(:mousepressed, 1.0, 2.0)

      assert_equal [1.0, 2.0, nil, nil, nil], received
    end

    def test_a_handler_returns_what_its_callback_returns
      define_callback(:focus) { |focused| focused ? :gained : :lost }

      assert_equal :gained, Callbacks.handle(:focus, true)
    end

    def test_the_quit_handler_calls_nothing
      define_callback(:quit) { flunk "the quit handler called quit" }

      assert_nil Callbacks.handle(:quit, 0)
    end

    def test_the_resize_handler_collects_garbage_only_without_a_resize_callback
      collections = GC.count
      Callbacks.handle(:resize, 800.0, 600.0)

      assert_operator GC.count, :>, collections

      define_callback(:resize) { |width, height| [width, height] }

      assert_equal [800.0, 600.0], Callbacks.handle(:resize, 800.0, 600.0)
    end

    def test_the_lowmemory_handler_calls_lowmemory_then_collects_garbage
      collections = nil
      define_callback(:lowmemory) { collections = GC.count }

      Callbacks.handle(:lowmemory)

      refute_nil collections
      assert_operator GC.count, :>=, collections + 2
    end

    def test_an_unknown_event_raises_loves_error
      error = assert_raises(RuntimeError) { Callbacks.handle(:nonsense) }

      assert_equal "Unknown event: nonsense", error.message
    end

    def test_every_handler_is_ported
      callbacks_lua = File.read(File.expand_path("../vendor/love/src/modules/love/callbacks.lua", __dir__))
      handlers = callbacks_lua[/love\.handlers = setmetatable\(\{(.*?)\n\t\}, \{/m, 1]
      names = handlers.scan(/^\t\t(\w+) = function/).flatten.map(&:to_sym)

      assert_includes names, :threaderror
      assert_equal names, Callbacks::HANDLERS.keys
    end

    # The signatures let a game define the callbacks that Lota calls, and no
    # other, so that Steep reports a name misspelled. The reference lists each
    # with its parameters, for a game's developer to declare.
    def test_the_signatures_have_each_callback_and_the_reference_its_parameters
      module_defaults = %i[run errorhandler errhand]

      assert_equal (Callbacks::HANDLERS.keys + %i[conf load update draw] + module_defaults).sort, signed_callbacks.sort
      assert_equal (signed_callbacks - module_defaults).sort, documented_callbacks.keys.sort
      documented_callbacks.slice(*Callbacks::HANDLERS.keys).each do |name, types|
        assert_operator types.size, :<=, Callbacks::HANDLERS.fetch(name).parameters.count { |kind, _| kind == :opt }, name
        assert_equal Callbacks::ENUM_ARGUMENTS.fetch(name, []), types.each_index.select { |index| types[index] == "Symbol" }, name
        assert_equal integers(name), types.each_index.select { |index| types[index] == "Integer" }, name
      end
    end

    # callbacks.lua:145-149: the handler passes the stopped Sources to the
    # game's callback, and one that returns a truthy value, as an Array is
    # in Ruby, keeps playback where it is.
    def test_the_audiodisconnected_handler_passes_the_sources_to_the_callback
      received = nil
      define_callback(:audiodisconnected) { |sources| received = sources }

      assert_nil Callbacks.handle(:audiodisconnected, [])
      assert_equal [], received
    end

    # tostring(msg) (callbacks.lua:222): a raised error's text is where it
    # was raised and its message, as Ruby prints an error it does not
    # rescue; anything else is its own text.
    def test_an_errors_text_is_where_it_was_raised_and_its_detailed_message
      raised = ArgumentError.new("bad\nworse")
      raised.set_backtrace(["main.rb:3:in 'Lota.update'", "callbacks.rb:56:in 'Lota::Callbacks.call'"])

      assert_equal "main.rb:3:in 'Lota.update': bad (ArgumentError)\nworse", Callbacks.error_message(raised)
      assert_equal "plain (RuntimeError)", Callbacks.error_message(RuntimeError.new("plain"))
      assert_equal "a message", Callbacks.error_message("a message")
    end

    # debug.traceback's layout: a heading, then each frame after a tab.
    def test_a_traceback_lays_out_ruby_frames_as_debug_traceback_does
      assert_equal "stack traceback:\n\ta.rb:1:in 'x'\n\tb.rb:2:in 'y'",
        Callbacks.traceback(["a.rb:1:in 'x'", "b.rb:2:in 'y'"])
    end

    # The names that sig/lota/callables.rbs lets a game define.
    private def signed_callbacks
      _, _, declarations = RBS::Parser.parse_signature(File.read(File.join(SIG, "callables.rbs")))
      interface = declarations.first.members.grep(RBS::AST::Declarations::Interface).find { |found| found.name.name == :_Callbacks }
      interface.members.map(&:name)
    end

    # The types of each callback's parameters in the reference, by its name.
    private def documented_callbacks
      File.read(File.join(SIG, "default_callbacks.rbs")).scan(/^  #     def self\.(\w+): (.*)$/).to_h do |name, type|
        [name.to_sym, RBS::Parser.parse_method_type(type).type.required_positionals.map { |parameter| parameter.type.to_s }]
      end
    end

    # Where the Integers are among the arguments of the event +name+, a touch's
    # id and a quit's status, which its callback doesn't get, among them.
    private def integers(name)
      return [] if name == :quit

      Callbacks::TOUCHES.include?(name) ? [0] : Callbacks::INTEGER_ARGUMENTS.fetch(name, [])
    end

    # Defines each of +definitions+ on Lota, as <tt>def Lota.name</tt> in a
    # game's main.rb does, replacing one already there.
    private def define_with_def(*definitions)
      definitions.each do |definition|
        name = definition[/\Adef (\w+)/, 1].to_sym
        Lota.singleton_class.remove_method(name) if Lota.singleton_methods(false).include?(name)
        Lota.singleton_class.class_eval(definition, __FILE__, __LINE__)
      end
    end

    # Objects allocated by +calls+ calls of the block, counted after one
    # count of a single call, which allocates each call site's inline
    # cache once, as test/native/allocation_test.rb counts.
    private def allocations(calls = 100, &)
      count(1, &)
      count(calls, &)
    end

    private def count(calls)
      GC.disable
      before = GC.stat(:total_allocated_objects)
      calls.times { yield }
      GC.stat(:total_allocated_objects) - before
    ensure
      GC.enable
    end

    # Asserts that +calls+ calls of the block allocate +each+ objects a
    # call. Ruby can grow a table of its own once after a method is
    # redefined, an object GC.stat counts but no call allocates, so a few
    # more than +each+ times +calls+ pass.
    private def assert_allocates(each, calls = 100, &)
      assert_in_delta each * calls, allocations(calls, &), 3
    end
    # Each event LÖVE hands a callback reaches the game's method of the same
    # name, with LÖVE's arguments in their order (callbacks.lua:11-139).
    def test_every_event_reaches_the_callback_of_its_name
      own = %i[quit resize lowmemory audiodisconnected]
      (Callbacks::HANDLERS.keys - own).each do |name|
        received = nil
        define_callback(name) { |*arguments| received = arguments }
        arguments = Array.new(Callbacks::HANDLERS.fetch(name).parameters.count { |kind, _| kind == :opt }) { |i| i + 1 }

        Callbacks.handle(name, *arguments)

        assert_equal arguments, received, name
      end
    end

    # A message can lack any argument, as one that a game pushes with only a
    # name does (love.event.push("focus")), and Lua then gives the callback nil.
    def test_every_callback_receives_nil_for_what_its_message_lacks
      (Callbacks::HANDLERS.keys - %i[quit resize lowmemory audiodisconnected]).each do |name|
        received = nil
        define_callback(name) { |*arguments| received = arguments }

        Callbacks.handle(name)

        assert_equal [nil] * Callbacks::HANDLERS.fetch(name).parameters.count { |kind, _| kind == :opt }, received, name
      end
    end

    def test_the_resize_and_audiodisconnected_callbacks_receive_nil_for_what_their_messages_lack
      received = {}
      define_callback(:resize) { |*arguments| received[:resize] = arguments }
      define_callback(:audiodisconnected) { |*arguments| received[:audiodisconnected] = arguments }

      Callbacks.handle(:resize)
      Callbacks.handle(:audiodisconnected)

      assert_equal({ resize: [nil, nil], audiodisconnected: [nil] }, received)
    end

    # debug.traceback's frames stand in for a message's, which has none.
    def test_a_message_that_is_no_exception_is_printed_with_where_it_was_printed
      out, = capture_io { Callbacks.error_printer("lost") }

      assert out.start_with?("Error: lost\nstack traceback:\n"), out
      assert_includes out, __FILE__
    end
  end
end
