# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Filesystem
    class File < Object
      # Wraps a File the engine opened.
      private_class_method def self.from_native(native)
        file = allocate
        file.instance_variable_set(:@native, native)
        file
      end

      def open(mode)
        opened = @native.open(EnumName.of(mode))
        return opened unless block_given? && opened.first

        begin
          yield self
        ensure
          close
        end
      end

      def close
        @native.close
      end

      def open?
        @native.open?
      end

      def mode
        name, = @native.mode #: [String]
        [name.to_sym]
      end

      def filename
        @native.filename
      end

      def extension
        @native.extension
      end

      def size
        @native.size
      end

      def read(container = nil, size = (no_size = true) && nil)
        case container
        when Symbol, String then read_into(EnumName.of(container), size)
        else
          ArgumentCount.none_after(1, no_size || (container.nil? && size.nil?))
          read_into(nil, container)
        end
      end

      # Reads +size+ bytes into the container type +container+ names.
      private def read_into(container, size)
        @native.read(container, size || -1).map do |value|
          value.is_a?(Native::FileData) ? FileData.__send__(:from_native, value) : value
        end
      end

      def write(data, size = nil)
        case data
        when String, Integer, Float then @native.write_string(data, size)
        when Lota::Data then @native.write_data(data.native, size)
        else raise TypeError, "wrong argument type #{data.class} (expected String or Lota::Data)"
        end
      end

      def flush
        @native.flush
      end

      def eof?
        @native.eof?
      end

      def tell
        @native.tell
      end

      def seek(position)
        @native.seek(position)
      end

      def set_buffer(mode, size = 0)
        @native.set_buffer(EnumName.of(mode), size)
      end

      def buffer
        case @native.buffer
        in [String => mode, Integer => size] then [mode.to_sym, size]
        end
      end

      def lines(&block)
        reader = Native::Filesystem::Lines.of_file(@native)
        return Filesystem.__send__(:enumerate_lines, reader) unless block

        Filesystem.__send__(:enumerate_lines, reader, &block)
      end
    end
  end
end
