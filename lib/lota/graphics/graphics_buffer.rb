# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class GraphicsBuffer < Object
      class Format < ::Data.define(:name, :format, :arraylength, :location, :offset, :size)
        include Lota::Record
      end

      # Wraps a Buffer the engine made.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        buffer = allocate
        buffer.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, buffer)
        buffer
      end

      def self.new(format, content, vertex: false, index: false, texel: false, shaderstorage: false,
        indirectarguments: false, usage: nil, debugname: nil
      )
        create(Deprecation.where(caller_locations(1, 1)), format, content, vertex:, index:, texel:, shaderstorage:,
          indirectarguments:, usage:, debugname:)
      end

      # Makes the buffer; +where+ is where a notice says it was made.
      private_class_method def self.create(where, format, content, vertex: false, index: false, texel: false, shaderstorage: false,
        indirectarguments: false, usage: nil, debugname: nil
      )
        uses = { vertex:, index:, texel:, shaderstorage:, indirectarguments: }
        names = uses.select { |_name, used| used }.keys.map(&:name)
        Native::Graphics.check_created
        usage_name = usage.nil? ? nil : setting_name(usage, "Symbol")
        debug_name = debugname.nil? ? nil : setting_name(debugname, "String")
        format_entries = -> { declarations(format, vertex ? true : false) } #: Proc
        native = Native::Graphics.new_buffer([
          format_entries,
          native_content(content),
          names,
          usage_name,
          debug_name,
])
        mark_deprecated_bindings(native, where)
        from_native(native)
      end

      # A setting luax_optbuffersettings reads as a string: a Symbol or
      # String as its name, a number as the text Lua makes of it, and a
      # TypeError for anything else, which says it +expected+ a kind.
      private_class_method def self.setting_name(value, expected)
        return EnumName.of(value) if value.is_a?(Symbol) || Lua.text?(value)

        raise TypeError, "wrong argument type #{value.class} (expected #{expected})"
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # luax_checkbufferformat and luax_checkdatadeclaration
      # (src/modules/graphics/wrap_Graphics.cpp:1764-1843) for Buffer.new
      # and Mesh.new: the declarations of +format+ as Arrays of the name,
      # the data format's name, the array length, and the binding
      # location or +nil+. A name is required for none, as LÖVE calls them
      # for a buffer and a mesh, and a location when +location+ is true.
      private_class_method def self.declarations(format, location)
        Native::Graphics.check_created
        case format
        when Symbol, String then [["", EnumName.of(format), 0, nil]]
        when Array then format.each_with_index.map { |entry, index| declaration(entry, index + 1, location) }
        else raise TypeError, "wrong argument type #{format.class} (expected Array)"
        end
      end

      # One member of the format table (lines 1743-1793), the +index+th,
      # counting from 1.
      private_class_method def self.declaration(entry, index, location)
        fields = case entry
        when Hash then entry
        when Format then entry.to_h
        else raise TypeError, "wrong argument type #{entry.class} (expected Hash)"
        end

        name = fields[:name]
        raise TypeError, "wrong argument type #{name.class} (expected String)" unless name.nil? || Lua.text?(name)

        format = fields[:format]
        unless format.is_a?(Symbol) || format.is_a?(String)
          raise ArgumentError, "'format' field expected in array element ##{index} of format table"
        end

        binding_location = fields[:location]
        if location && !binding_location.is_a?(Numeric)
          raise ArgumentError, "'location' field expected in array element ##{index} of format table"
        end

        raise TypeError, "wrong argument type #{binding_location.class} (expected Integer)" unless binding_location.nil? || Lua.text?(binding_location)

        [
          EnumName.of(name),
          EnumName.of(format),
          integer(fields[:arraylength]),
          binding_location && Lua.check_integer(binding_location),
]
      end

      # luax_intflag: an Integer field, 0 when nil.
      private_class_method def self.integer(value)
        Lua.number(value).to_i
      end

      # SPDX-SnippetEnd

      # What the engine reads of the content: a Lota::Data's engine object,
      # and anything else as it is.
      private_class_method def self.native_content(content)
        content.is_a?(Lota::Data) ? content.__send__(:native) : content
      end

      # luax_validatebuffervertexbindings (wrap_Graphics.cpp:1845-1864): the
      # notice for a vertex format that names its attributes but gives no
      # location.
      private_class_method def self.mark_deprecated_bindings(native, where)
        return unless native.legacy_vertex_bindings?

        Deprecation.mark("vertex format 'name' fields in Meshes and Buffers", :custom, :replaced,
          "'location' field containing a binding location number value.", where:)
      end

      def set_array_data(data, source = nil, destination = nil, count = nil)
        @native.set_array_data([GraphicsBuffer.__send__(:native_content, data), source, destination, count])
        nil
      end

      def clear(offset = nil, size = nil)
        @native.clear(offset, size)
      end

      def element_count
        @native.element_count
      end

      def element_stride
        @native.element_stride
      end

      def size
        @native.size
      end

      def format
        @native.format.map do |name, format, arraylength, location, offset, size|
          Format.new(name:, format: format.to_sym, arraylength:, location:, offset:, size:)
        end
      end

      def buffer_type?(type)
        @native.buffer_type?(EnumName.of(type))
      end

      def debug_name
        @native.debug_name
      end
    end

    module Buffer
      def self.new(format, content, **settings)
        GraphicsBuffer.__send__(:create, Deprecation.where(caller_locations(1, 1)), format, content, **settings)
      end

      def self.===(object)
        case object
        when GraphicsBuffer then true
        else false
        end
      end
    end
  end
end
