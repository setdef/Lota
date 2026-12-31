# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Data < Object
    # Wraps a plain Data the engine made, as love.data's functions return
    # for the container +:data+.
    private_class_method def self.from_native(native)
      data = allocate
      data.instance_variable_set(:@native, native)
      data.freeze
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.compress(container, format, source, level = nil)
      native = Native::Data.compress(EnumName.of(format), level || -1, EnumName.of(container), source_of(source))
      native.is_a?(String) ? native : CompressedData.__send__(:from_native, native)
    end

    def self.decompress(container, compressed, source = (no_source = true) && nil)
      native = if compressed.is_a?(CompressedData)
        ArgumentCount.none_after(2, no_source)
        Native::Data.decompress_compressed_data(EnumName.of(container), compressed.__send__(:native))
      else
        Native::Data.decompress(EnumName.of(compressed), source_of(source), EnumName.of(container))
      end
      result_of(native)
    end

    def self.encode(container, format, source, line_length = nil)
      result_of(Native::Data.encode(EnumName.of(format), line_length || 0, EnumName.of(container), source_of(source)))
    end

    def self.decode(container, format, source)
      result_of(Native::Data.decode(EnumName.of(format), source_of(source), EnumName.of(container)))
    end

    def self.hash(*arguments)
      return super() if arguments.empty?

      container, function, source = arguments
      ArgumentCount.check(arguments.size, 3)
      if Native::Data.hash_function?(EnumName.of(container))
        Deprecation.mark("Lota::Data.hash", :functionvariant, :replaced, "variant with container return type parameter",
          where: Deprecation.where(caller_locations(1, 1)))
        ArgumentCount.check(arguments.size, 2)
        container, function, source = :string, container, function #: [Symbol, Symbol | String, source]
      end
      result_of(Native::Data.hash_bytes(EnumName.of(container), source_of(source), EnumName.of(function)))
    end

    def self.pack(container, *arguments)
      if container.is_a?(ByteData)
        offset, format, *values = arguments
        pack_into(container, offset, format, values)
      else
        name = EnumName.of(container)
        Native::Data.check_container(name)
        format, *values = arguments
        packed = Packing.pack(format, values, 2)
        (name == "data") ? from_native(Native::Data.new_data_of_string(packed)) : packed
      end
    end

    def self.unpack(format, source, position = nil)
      bytes = case source
      when Data then source.size.zero? ? "".b : source.string.b
      when String, Integer, Float then Lua.text(source).b
      else raise TypeError, "wrong argument type #{source.class} (expected String or Lota::Data)"
      end
      Packing.unpack(format, bytes, position)
    end

    def self.packed_size(format)
      Packing.packed_size(format)
    end

    # w_pack with a ByteData (src/modules/data/wrap_DataModule.cpp:356-376):
    # the packed bytes written into +data+ from byte +offset+, which LÖVE
    # reads as a number and casts to a size_t, as the processor converts
    # a negative one, to 0.
    private_class_method def self.pack_into(data, offset, format, values)
      offset = Lua.check_number(offset)
      start = offset.positive? ? offset.to_i : 0
      packed = Packing.pack(format, values, 3)
      if start + packed.bytesize > data.size
        raise "The given byte offset and pack format parameters do not fit within the ByteData's size."
      end

      data.__send__(:native).set_string(packed, start)
      data
    end

    # The engine's object for a Lota::Data, or +source+ itself.
    private_class_method def self.source_of(source)
      case source
      when Data then source.__send__(:native)
      when String, Integer, Float then Lua.text(source)
      else raise TypeError, "wrong argument type #{source.class} (expected String or Lota::Data)"
      end
    end

    # A String, or the Ruby wrapper of the Data the engine made.
    private_class_method def self.result_of(native)
      native.is_a?(String) ? native : from_native(native)
    end

    # SPDX-SnippetEnd

    #--
    def size
      native.size
    end

    def pointer
      Pointer.at(native.pointer)
    end

    def ffi_pointer
      Pointer.at(native.pointer, size)
    end

    def string(offset = 0, size = nil)
      native.string(offset, size)
    end

    def perform_atomic(*arguments, &block)
      native.perform_atomic([block, *arguments])
    end

    def float(offset, count = 1)
      native.float(offset, count)
    end

    def double(offset, count = 1)
      native.double(offset, count)
    end

    def int8(offset, count = 1)
      native.int8(offset, count)
    end

    def int16(offset, count = 1)
      native.int16(offset, count)
    end

    def int32(offset, count = 1)
      native.int32(offset, count)
    end

    def uint8(offset, count = 1)
      native.uint8(offset, count)
    end

    def uint16(offset, count = 1)
      native.uint16(offset, count)
    end

    def uint32(offset, count = 1)
      native.uint32(offset, count)
    end
  end
end

require_relative "pointer"
require_relative "data/packing"
require_relative "data/byte_data"
require_relative "data/compressed_data"
require_relative "data/data_view"
