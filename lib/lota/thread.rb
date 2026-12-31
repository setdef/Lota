# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "thread/message"
require_relative "thread/body"
require_relative "thread/channel"
require_relative "thread/thread"

module Lota
  # Code that runs beside the game, translated from love.thread.
  #
  # A game that loads a level, decodes sounds, or searches a path while it
  # keeps drawing needs that work off the game loop, and a way to hand
  # results back without two pieces of code changing one object at once.
  #
  # Lota::Thread runs each thread's code in a Ruby Ractor of its own, as
  # LÖVE runs each in a Lua state of its own, and threads talk through
  # Channels, queues any of them may push to and pop from. A Channel keeps
  # a copy of what was pushed, as LÖVE's keeps a Variant, so what the
  # pusher changes afterward never reaches the queue, and each pop, demand,
  # or peek hands back a fresh copy the receiver may change, as LÖVE hands
  # back a new table: Strings, Arrays, and Hashes arrive unfrozen, all
  # through. Every one of Lota's objects goes as itself, as LÖVE passes
  # its objects, and reaches the thread that pops it as a wrapper of that
  # thread's own, of the same object, as LÖVE gives each Lua state a
  # userdata of its own: a release in one thread ends only that thread's
  # use of it. The Ruby values a game sets on an object, a Body's user
  # data or a World's callbacks, stay with the thread that set them, which
  # alone may use them, as they stay in the Lua state that set them in
  # LÖVE; Ruby lets no other Ractor touch them, and another thread that
  # tries meets Ractor::IsolationError.
  #
  # A thread's code may use every module but Lota::Graphics and
  # Lota::Window, which LÖVE keeps on the main thread: in a thread
  # <tt>lota.graphics</tt> and <tt>lota.window</tt> are +nil+, and their
  # functions raise ThreadError.
  #
  # Ruby calls Ractors experimental and warns once, as a program makes its
  # first; Lota turns that warning off while it makes a thread's Ractor,
  # and back on after, so a game's threads print nothing Lua's would not.
  #
  # === Example
  #
  #   # main.rb
  #   def Lota.load
  #     @loader = Lota::Thread::Thread.new("loader.rb")
  #     @loader.start("level1.txt")
  #   end
  #
  #   def Lota.update(dt)
  #     level = Lota::Thread.channel("levels").pop
  #     @level = level if level
  #   end
  #
  #   # loader.rb
  #   name = ARGV.first
  #   contents, = Lota::Filesystem.read(name)
  #   Lota::Thread.channel("levels").push(contents)
  module Thread
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # The Channel named +name+, matching love.thread.getChannel
    # (src/modules/thread/wrap_ThreadModule.cpp, w_getChannel): the same
    # channel each time, in every thread, made the first time any thread
    # asks for the name.
    #
    # [name] String name of the channel.
    #
    # Two calls return Channels that are <tt>==</tt>, as LÖVE's are.
    # Raises RuntimeError when the thread module is not open.
    #
    # === Example
    #
    #   Lota::Thread.channel("progress").push(0.5)
    def self.channel(name)
      Channel.__send__(:from_native, Native::Thread.channel(name))
    end

    # SPDX-SnippetEnd
  end
end
