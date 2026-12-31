# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Thread
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib
    #
    # Translated from LÖVE's Channel (src/modules/thread/wrap_Channel.cpp
    # and Channel.cpp).

    #--
    class Channel < Object
      # Wraps a Channel the engine made.
      private_class_method def self.from_native(native)
        channel = allocate
        channel.instance_variable_set(:@native, native)
        channel.freeze
      end

      def self.new
        from_native(Native::Thread.new_channel)
      end

      def push(value)
        native.push(Message.share(value, 1, "push", Message::CHANNEL_EXPECTED))
      end

      def supply(value, timeout = nil)
        native.supply(Message.share(value, 1, "supply", Message::CHANNEL_EXPECTED), seconds(timeout))
      end

      def pop
        Message.receive(native.pop)
      end

      def demand(timeout = nil)
        Message.receive(native.demand(seconds(timeout)))
      end

      def peek
        Message.receive(native.peek)
      end

      def count
        native.count
      end

      def read?(id)
        native.read?(Lua.check_number(id))
      end

      def clear
        native.clear
        nil
      end

      def perform_atomic(*)
        raise ArgumentError, "no block given" unless block_given?

        native.lock
        begin
          yield(self, *)
        ensure
          native.unlock
        end
      end

      # The timeout LÖVE reads when it is a number (lua_isnumber), as a
      # Float, or +nil+.
      private def seconds(timeout)
        Lua.number(timeout)&.to_f
      end
    end

    # SPDX-SnippetEnd
  end
end
