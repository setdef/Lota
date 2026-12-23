# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "strscan"
# Not require_relative "../variant": RubyGems 4.1's gem build would warn
# that it loads a compiled extension, as lib/lota/fuser/screen.rb says.
require "lota/variant"

module Lota
  module Restart
    # The text a restart's value is held as between two runs, which copies
    # it as the event queue carries one, and refuses what the queue cannot
    # carry. :nodoc:
    module Text
      # The text of +value+. :nodoc:
      def self.write(value)
        Writer.new.text_of(value)
      end

      # The value +text+ holds, which write wrote. :nodoc:
      def self.parse(text)
        Reader.new(text).value
      end

      # Writes one value, keeping the tables it is inside. :nodoc:
      class Writer
        def initialize # :nodoc:
          @outer = [] #: Array[table]
        end

        # The text of +value+, inside the tables being written. :nodoc:
        def text_of(value)
          case value
          when nil then "nil:"
          when true, false then "boolean:#{value}"
          when Integer, Float then "number:#{[value.to_f].pack('G').unpack1('H*')}"
          when String then "string:#{value.b.unpack1('H*')}"
          when Symbol then "string:#{value.name.b.unpack1('H*')}"
          when Array then table(value, value.each.with_index(1).map { |element, key| [key, element] })
          when Hash then table(value, value.to_a)
          else "pointer:#{address(value)}"
          end
        end

        # The address of the Fiddle::Pointer +value+.
        private def address(value)
          unless Pointer.pointer?(value)
            raise Unsupported, "can't restart with a #{value.class}: only nil, booleans, numbers, strings, pointers and tables cross"
          end

          pointer = value #: Fiddle::Pointer
          pointer.to_i
        end

        # The text of +table+, whose +pairs+ are its keys and values.
        private def table(table, pairs)
          inside(table) do
            "table:(#{pairs.map { |key, element| "#{text_of(key)},#{text_of(element)}" }.join(';')})"
          end
        end

        # Returns the block's value, having written inside +table+, which
        # must be one the writer can enter.
        private def inside(table)
          raise Unsupported, "Cycle detected in table" if @outer.any? { |outer| outer.equal?(table) }
          raise Unsupported, "can't restart with tables nested more than #{MAXIMUM_DEPTH} deep" if @outer.size >= MAXIMUM_DEPTH

          @outer.push(table)
          text = yield
          @outer.pop
          text
        end
      end

      # Reads one text into the tokens Lota::Variant reads a value from,
      # with a String's bytes as they are. :nodoc:
      class Reader
        def initialize(text) # :nodoc:
          @scanner = StringScanner.new(text.b)
          @tokens = [] #: Array[Variant::token]
          @depth = 0
        end

        # The value the whole text holds, or ArgumentError. :nodoc:
        def value
          read
          refuse unless @scanner.eos?

          Variant.read(@tokens)
        end

        # Reads the value at the scanner's position.
        private def read
          if @scanner.skip(/nil:/) then @tokens << nil
          elsif @scanner.skip(/boolean:true/) then @tokens << true
          elsif @scanner.skip(/boolean:false/) then @tokens << false
          elsif @scanner.scan(/number:(\h{16})/) then @tokens << captured_bytes.unpack1("G")
          elsif @scanner.scan(/string:((?:\h\h)*)/) then @tokens << captured_bytes
          elsif @scanner.scan(/pointer:(\d+)/) then @tokens << @scanner[1].to_i
          elsif @depth < MAXIMUM_DEPTH && @scanner.skip(/table:\(/) then table
          else refuse
          end
        end

        # The bytes the hex digits the scanner last matched spell.
        private def captured_bytes
          [@scanner[1].to_s].pack("H*")
        end

        # Reads the rest of the table whose opening parenthesis the scanner
        # has passed, up to and with its closing one, as Variant::TABLE,
        # the number of its pairs, and each key and value.
        private def table
          @tokens.push(Variant::TABLE, 0)
          count_at = @tokens.size - 1
          @depth += 1
          @tokens[count_at] = pairs
          @depth -= 1
        end

        # Reads a table's pairs and its closing parenthesis, and returns
        # how many pairs there were.
        private def pairs
          return 0 if @scanner.skip(/\)/)

          count = 0
          loop do
            pair
            count += 1
            return count if @scanner.skip(/\)/)

            expect(/;/)
          end
        end

        # Reads a key and its value.
        private def pair
          read
          expect(/,/)
          read
        end

        # Reads +delimiter+, or raises ArgumentError.
        private def expect(delimiter)
          refuse unless @scanner.skip(delimiter)
        end

        private def refuse
          raise ArgumentError, "not a restart value"
        end
      end

      private_constant :Writer, :Reader
    end
  end
end
