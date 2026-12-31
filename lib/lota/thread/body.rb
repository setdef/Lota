# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "message"

module Lota
  module Thread
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # The Ractor a thread's code runs in.
    module Body
      # Starts the Ractor that runs +thread+ with +arguments+, which are
      # shareable.
      def self.start(thread, arguments)
        started = false
        load_decorations
        quietly { ractor(thread, arguments) }
        started = true
      ensure
        # A Ractor that never started never ends its run.
        thread.__send__(:native).finish unless started
      end

      # The gems Ruby decorates an error's message with, which it loads
      # by autoload the first time it prints an error (error.c,
      # require_decoration_gems).
      DECORATIONS = %i[ErrorHighlight DidYouMean SyntaxSuggest].freeze

      # Loads DECORATIONS on the main Ractor, before a thread can print an
      # error, which #error keeps as Ruby prints it. Ruby 4.1 fires an
      # autoload in another Ractor by first asking, in that Ractor,
      # whether its file is loaded, which rebuilds the expanded load path
      # that every Ractor shares, after $LOAD_PATH has changed, out of
      # that Ractor's own objects; once the Ractor ends, the next
      # collection marks them, freed, and Ruby stops with "[BUG] try to
      # mark T_NONE object". Loaded once, they fire no autoload in any
      # Ractor, whenever $LOAD_PATH changes. +names+ has Ruby's constants.
      private_class_method def self.load_decorations(main: Ractor.main?, names: ::Object)
        return unless main

        DECORATIONS.each { |name| names.const_get(name) if names.autoload?(name) }
      end

      # Runs the block with Ruby's warnings of experimental features off,
      # on the main Ractor, and then as they were. Ruby warns once, as
      # the main Ractor makes a program's first Ractor, that Ractors are
      # experimental (ractor.rb, Ractor.new); a LÖVE game's
      # threads print nothing of the kind. Another Ractor makes no first
      # one, and may not change the setting.
      private_class_method def self.quietly(main: Ractor.main?)
        return yield unless main

        experimental = Warning[:experimental]
        Warning[:experimental] = false
        begin
          yield
        ensure
          Warning[:experimental] = experimental
        end
      end

      # The Ractor itself, which receives +thread+ as its own wrapper of
      # the same engine object (Message.carry).
      private_class_method def self.ractor(thread, arguments)
        carried = Ractor.make_shareable(Message.carry(thread))
        # One line, since Ruby counts nothing another Ractor runs.
        Ractor.new(carried, arguments, name: thread.__send__(:native).name) { |started, values| Body.enter(started, values) }
      end

      # What the thread's Ractor runs, given what it received.
      def self.enter(carried, arguments)
        # @type var own: Lota::Thread::Thread
        own = Message.receive(carried)
        run(own, arguments)
      end

      # The files a thread requires before its code runs, as
      # LuaThread::threadFunction requires love, love.thread, and
      # love.filesystem (LuaThread.cpp:66-82), in that order.
      REQUIRES = %w[lota lota/thread lota/filesystem].freeze

      # Runs +thread+'s code with +arguments+ as its +ARGV+, in the
      # thread's Ractor, and reports how it ended, step for step as
      # LuaThread::threadFunction runs a thread's chunk and keeps its
      # error (LuaThread.cpp:50-115). The Ractor and an object of its own
      # stand for the new Lua state with Lua's libraries open. It then
      # requires REQUIRES, as LÖVE requires its modules there, and as
      # LÖVE requires love.filesystem so that a thread's require finds
      # the game's files; Ruby 4.1 runs a Ractor's require in the main
      # Ractor, whose $LOAD_PATH holds the game's folder (Lota::Boot).
      # LÖVE's window and graphics, which it preloads as errors, are
      # +nil+ through <tt>lota.window</tt> and <tt>lota.graphics</tt>
      # here, and raise ThreadError. Then the code runs, with a fresh
      # copy of +arguments+ in its +ARGV+ (Message.receive), as
      # LÖVE pushes the arguments anew. The errors that end it with one
      # are those Lota's error handler takes from a game
      # (Lota::Callbacks::ERRORS), as Lua's pcall takes a chunk's
      # errors; an +exit+ in its code ends it without one.
      def self.run(thread, arguments)
        native = thread.__send__(:native)
        error = nil
        begin
          main = ::Object.new
          REQUIRES.each { |feature| require feature }
          main.singleton_class.const_set(:ARGV, Message.receive(arguments))
          Lota::Thread.__send__(:evaluate, main, native.code, native.name.delete_prefix("@"))
        rescue *Callbacks::ERRORS => e
          error = e.full_message(highlight: false)
        ensure
          native.finish(error)
        end
        nil
      end
    end
    private_constant :Body

    # SPDX-SnippetEnd
  end
end

# Outside module Lota, since Ruby looks up the constants in code that is
# evaluated from text where the call is: from Body.run, +Math+ would be
# Lota::Math, and a private constant of Lota's would be in reach.
class << Lota::Thread
  # Runs +code+, a thread's, from the file named +name+, with +object+ as
  # its +self+.
  private def evaluate(object, code, name)
    object.instance_eval(code, name, 1)
  end
end
