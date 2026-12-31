# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Data
    class ByteData < Data
      # Wraps a ByteData the engine made, such as one
      # Lota::Data.decompress returns.
      private_class_method def self.from_native(native)
        data = allocate
        data.instance_variable_set(:@native, native)
        data.freeze
      end

      def self.new(source, offset = (alone = true) && nil, size = nil)
        ArgumentCount.none_after(1, alone) unless source.is_a?(Data)
        native = case source
        when Data then Native::Data.new_byte_data_of_data(source.__send__(:native), offset, size)
        when String then Native::Data.new_byte_data_of_string(source)
        else Native::Data.new_byte_data_of_size(source)
        end
        from_native(native)
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end

      def string=(string_and_offset)
        string, offset = ArgumentCount.written(string_and_offset, 1..2) #: [text_or_number, number_or_text?]
        @native.set_string(string, offset.nil? ? 0 : offset)
      end

      def float=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_float(offset, values)
      end

      def double=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_double(offset, values)
      end

      def int8=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_int8(offset, values)
      end

      def uint8=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_uint8(offset, values)
      end

      def int16=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_int16(offset, values)
      end

      def uint16=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_uint16(offset, values)
      end

      def int32=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_int32(offset, values)
      end

      def uint32=(offset_and_values)
        offset, values = ByteData.__send__(:offset_and_values, offset_and_values)
        @native.set_uint32(offset, values)
      end

      # The offset and the values a writer of numbers is given, as LÖVE
      # reads them: the values are a table when the first is one, and
      # otherwise every argument after the offset.
      private_class_method def self.offset_and_values(arguments)
        offset, *rest = arguments
        [offset, ListArgument.values(rest, 1)] #: [Float | Integer, Array[Float | Integer]]
      end
    end
  end
end
