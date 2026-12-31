# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Event
    def self.pump(wait_timeout = 0)
      Native::Event.pump(wait_timeout)
    end

    def self.poll
      return enum_for(:poll) unless block_given?

      while (message = Callbacks.poll)
        name, arguments = message
        yield name, *arguments
      end
      nil
    end

    def self.push(name, *arguments)
      unless name.is_a?(Symbol) || Lua.text?(name)
        raise TypeError, "wrong argument type #{name.class} for name (expected Symbol or String)"
      end

      values = arguments.take_while { |argument| !argument.nil? }.each.with_index(2).map do |argument, position|
        tokens = Variant.tokens(argument) if Variant.value?(argument)
        if tokens.nil? || tokens.first == Variant::UNKNOWN
          raise ArgumentError, "Argument #{position} can't be stored safely\nExpected boolean, number, string or userdata."
        end

        tokens
      end
      Native::Event.push(EnumName.of(name), values)
    end

    def self.wait
      Deprecation.mark("Lota::Event.wait", :function, :replaced, "waitTimeout parameter in Lota::Event.pump",
        where: Deprecation.where(caller_locations(1, 1)))
      message = Callbacks.message(Native::Event.wait)
      message && [message.first, *message.last]
    end

    def self.clear
      Native::Event.clear
    end

    def self.quit(*arguments)
      values = arguments.empty? ? [nil] : arguments
      Native::Event.quit(values.map { |argument| Variant.tokens(argument) })
    end

    def self.restart(*)
      quit("restart", *)
    end

    def self.modal_draw_callback=(callable)
      unless callable.nil? || callable.respond_to?(:call)
        raise TypeError, "wrong argument type #{callable.class} (expected a callable)"
      end

      frame = callable #: (::Object & _Callable)?
      Native::Event.set_modal_draw_callback(frame && -> { Variant.results(frame.call) })
    end
  end
end
