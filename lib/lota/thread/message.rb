# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Thread
    # What goes between threads: the values a Channel keeps and a thread
    # starts with. Each is a value that Ractors share, as LÖVE's Variant is
    # one that Lua states share, made with share and read with receive.
    module Message
      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # What LÖVE's Channel says it carries when it is given something else
      # (src/modules/thread/wrap_Channel.cpp:39 and 53).
      CHANNEL_EXPECTED = "boolean, number, string, love type, or table expected"

      # What LÖVE's Thread:start says it passes (wrap_LuaThread.cpp:48).
      START_EXPECTED = "boolean, number, string, love type, or flat table expected"

      # What a thread is given in place of a Fiddle::Pointer, which LÖVE's
      # light userdata is in Lota: Fiddle isn't safe outside the main Ractor, so
      # one can't be made there.
      NO_POINTER = "a Fiddle::Pointer works on the main thread alone, so pass the Lota::Data that it points into"

      # An engine object a message holds: the class of Lota's that wrapped
      # it, and the engine's Carried, which keeps the object for whichever
      # Ractor receives it (ext/lota/native/thread.hpp), as LÖVE's Variant
      # keeps the object a channel carries.
      class Carried < ::Data.define(:lota_class, :carried)
      end

      # +value+ as a value Ractors share, for the argument at +position+ of
      # the method +name+: a frozen copy, as Ractor.make_shareable copies
      # what Ractors can't share as it is, with each engine object in it
      # carried as a Carried, as LÖVE's Variant carries any of its objects.
      # Raises RuntimeError, with LÖVE's message, for a table that holds
      # itself, and ArgumentError, with LÖVE's message
      # +expected+, for a value that cannot be one, such as a Proc, which
      # LÖVE refuses as it refuses a Lua function, and for a Fiddle::Pointer,
      # with NO_POINTER.
      def self.share(value, position, name, expected)
        raise ArgumentError, "bad argument ##{position} to '#{name}' (#{NO_POINTER})" if pointer_in?(value)

        begin
          Ractor.make_shareable(carry(value), copy: true)
        rescue Ractor::Error, TypeError, ArgumentError
          raise ArgumentError, "bad argument ##{position} to '#{name}' (#{expected})"
        end
      end

      # Whether +value+ is a Fiddle::Pointer, or an Array or a Hash with one in
      # it, as far down as an Array or a Hash that holds itself.
      private_class_method def self.pointer_in?(value, outer = [])
        return false if outer.any? { |table| table.equal?(value) }

        case value
        when Array then value.any? { |element| pointer_in?(element, [*outer, value]) }
        when Hash then value.any? { |key, element| pointer_in?([key, element], [*outer, value]) }
        else Pointer.pointer?(value)
        end
      end

      # +value+ with each engine object in it, inside Arrays and Hashes too,
      # replaced by its Carried. Raises RuntimeError for a table inside
      # itself, one of +outer+, as luax_checkvariant does
      # (src/common/runtime.cpp:778-784).
      def self.carry(value, outer = [])
        raise "Cycle detected in table" if outer.any? { |table| table.equal?(value) }

        case value
        when Lota::Object
          Carried.new(lota_class: value.class,
            carried: Ractor.make_shareable(Native::Thread.carry(value.__send__(:native))))
        when Array
          inside = [*outer, value]
          value.map { |element| carry(element, inside) }
        when Hash
          inside = [*outer, value]
          value.to_h { |key, element| [carry(key, inside), carry(element, inside)] }
        else value
        end
      end

      # A fresh copy of +value+, a message a Channel kept or an argument a
      # thread was started with, which Ractors share, for the Ractor that
      # receives it to change, as LÖVE pushes a Variant's string and table
      # anew for the Lua state that pops it (luax_pushvariant): every String,
      # Array, and Hash in it is copied, unfrozen, and each engine object it
      # carried is wrapped for this Ractor, by this Ractor's wrapper of the
      # object, as LÖVE pushes a userdata of the Lua state that pops it.
      # Everything else comes back as itself: numbers, Symbols, nil, and
      # booleans, which Ruby never copies; and any other Ruby object, which
      # has no LÖVE counterpart, as the frozen copy Ractors share.
      def self.receive(value)
        case value
        when Carried then value.lota_class.__send__(:from_native, value.carried.object)
        when String then value.dup
        when Array then value.map { |element| receive(element) }
        when Hash then value.to_h { |key, element| [receive(key), receive(element)] }
        else value
        end
      end

      # SPDX-SnippetEnd
    end
    private_constant :Message
  end
end
