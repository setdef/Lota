# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Mesh < Object
      class VertexFormat < ::Data.define(:name, :location, :format, :arraylength, :offset)
        include Lota::Record
      end

      # Wraps a Mesh the engine made.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        mesh = allocate
        mesh.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, mesh)
        mesh
      end

      # :call-seq:
      #   new(vertices, mode, usage = :dynamic)
      #   new(format, vertices, mode, usage = :dynamic)
      #   new(attributes, mode)
      def self.new(first, second, third = (no_third = true) && nil, fourth = (no_fourth = true) && nil)
        unless first.is_a?(Array) || first.is_a?(Numeric)
          raise ArgumentError, "table or number expected"
        end

        where = Deprecation.where(caller_locations(1, 1))
        attributes = buffer_attributes(first)
        native = if attributes
          ArgumentCount.none_after(2, no_third)
          Native::Graphics.new_mesh_from_buffers(attributes, name_of(second))
        elsif first.is_a?(Array) && vertices?(second)
          custom(first, second, third, fourth, where)
        else
          ArgumentCount.none_after(3, no_fourth)
          Native::Graphics.new_standard_mesh(first, name_of(second), third.nil? ? nil : name_of(third))
        end
        GraphicsBuffer.__send__(:mark_deprecated_bindings, native, where)
        from_native(native)
      end

      # Whether +value+ is what newCustomMesh reads its vertices from, as
      # w_newMesh tells it by the type of argument 2: a table, a number, or
      # a Data.
      private_class_method def self.vertices?(value)
        value.is_a?(Array) || value.is_a?(Numeric) || value.is_a?(Lota::Data)
      end

      # A mode's name, which LÖVE requires to be a string.
      private_class_method def self.name_of(mode)
        return EnumName.of(mode) if mode.is_a?(Symbol) || Lua.text?(mode)

        raise TypeError, "wrong argument type #{mode.class} (expected Symbol)"
      end

      # luax_isbufferattributetable and luax_checkbufferattributetable
      # (wrap_Graphics.cpp:2229-2295): when +value+ is an Array whose first
      # Hash has a Buffer for its +:buffer+, every attribute of it for the
      # engine, as an Array of the buffer, location, name, step, location
      # in the buffer, name in the buffer, and start index; otherwise +nil+.
      private_class_method def self.buffer_attributes(value)
        return nil unless value.is_a?(Array)

        first = value.first
        return nil unless first.is_a?(Hash) && first[:buffer].is_a?(GraphicsBuffer)

        value.map do |attribute|
          raise TypeError, "wrong argument type #{attribute.class} (expected Hash)" unless attribute.is_a?(Hash)

          buffer = attribute[:buffer]
          raise TypeError, "wrong argument type #{buffer.class} (expected Lota::Graphics::GraphicsBuffer)" unless buffer.is_a?(GraphicsBuffer)

          step = attribute[:step]
          [
            buffer.__send__(:native),
            attribute[:location],
            attribute[:name] && EnumName.of(attribute[:name]),
            step && EnumName.of(step),
            attribute[:locationinbuffer],
            attribute[:nameinbuffer] && EnumName.of(attribute[:nameinbuffer]),
            attribute[:startindex],
          ]
        end
      end

      # newCustomMesh (wrap_Graphics.cpp:2073-2227), which reads a format
      # of declarations, or LÖVE's older arrays of an attribute's name,
      # data type, and component count.
      private_class_method def self.custom(format, vertices, mode, usage, where)
        mode_name = name_of(mode)
        usage_name = usage.nil? ? nil : name_of(usage)
        Native::Graphics.new_custom_mesh([
          -> { custom_declarations(format, where) },
          GraphicsBuffer.__send__(:native_content, vertices),
          mode_name,
          usage_name,
])
      end

      # The declarations of a custom mesh's +format+, read after its mode
      # and usage, as newCustomMesh reads them (lines 2063-2136).
      private_class_method def self.custom_declarations(format, where)
        raise ArgumentError, "table of tables expected" if format.empty?

        declarations = format.map.with_index(1) do |entry, index|
          (legacy_declaration?(entry) && entry.is_a?(Array)) ? legacy_declaration(entry) : GraphicsBuffer.__send__(:declaration, entry, index, true)
        end
        mark_legacy_format(format, where)
        declarations
      end

      # Whether +entry+ is LÖVE's older array of a name, a data type, and
      # a component count: an Array, where the newer is a Hash.
      private_class_method def self.legacy_declaration?(entry)
        entry.is_a?(Array) && !entry.empty?
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # The older format of an attribute, {name, datatype, components}
      # (wrap_Graphics.cpp:2099-2146), as a declaration.
      private_class_method def self.legacy_declaration(entry)
        name, type, components = entry
        name = legacy_string(name)
        type = legacy_string(type)
        count = Lua.check_integer(components)
        format = legacy_format(type, count)
        unless format
          raise ArgumentError, "Invalid vertex data type '#{type}', expected one of: 'float', 'byte', 'unorm8', 'unorm16'"
        end

        [name, format, 0, nil]
      end

      # A name or data type of the older format, which luaL_checkstring
      # reads: a String or Symbol as its name, or a number as the text Lua
      # makes of it; anything else is a TypeError.
      private_class_method def self.legacy_string(value)
        return EnumName.of(value) if value.is_a?(Symbol) || Lua.text?(value)

        raise TypeError, "wrong argument type #{value.class} (expected String)"
      end

      # The data format a type and component count name.
      private_class_method def self.legacy_format(type, components)
        case type
        when "byte", "unorm8" then legacy_components(type, components, 4 => "unorm8vec4")
        when "unorm16" then legacy_components(type, components, 2 => "unorm16vec2", 4 => "unorm16vec4")
        when "float" then legacy_components(type, components, 1 => "float", 2 => "floatvec2", 3 => "floatvec3", 4 => "floatvec4")
        end
      end

      # The data format +formats+ names for +components+ of +type+, or the
      # RuntimeError LÖVE raises for a count the type has no format for.
      private_class_method def self.legacy_components(type, components, formats)
        formats.fetch(components) do
          raise "Invalid component count (#{components}) for vertex data type #{type}"
        end
      end

      # SPDX-SnippetEnd

      # The deprecation LÖVE marks for a format of older arrays
      # (wrap_Graphics.cpp:2148-2150).
      private_class_method def self.mark_legacy_format(format, where)
        return unless format.any? { |entry| legacy_declaration?(entry) }

        Deprecation.mark("vertex format array values in Lota::Graphics::Mesh.new", :custom, :replaced,
          "named table fields 'format' and 'location'", where:)
      end

      def set_vertices(data, start = nil, count = nil)
        @native.set_vertices([GraphicsBuffer.__send__(:native_content, data), start, count])
        nil
      end

      def vertex=(arguments)
        index, *numbers = arguments
        row = ListArgument.values(numbers, 1)
        @native.set_vertex(index, row, !row.equal?(numbers))
      end

      def vertex(index)
        @native.vertex(index)
      end

      def vertex_attribute=(arguments)
        @native.set_vertex_attribute(arguments)
      end

      def vertex_attribute(vertex, attribute)
        @native.vertex_attribute([vertex, attribute])
      end

      def vertex_count
        @native.vertex_count
      end

      def vertex_format
        @native.vertex_format.map do |name, location, format, arraylength, offset|
          VertexFormat.new(name:, location:, format: format.to_sym, arraylength:, offset:)
        end
      end

      def attribute_enabled=(arguments)
        attribute, enable = ArgumentCount.several(arguments, 2)
        flag = case enable
        when true then true
        when false then false
        else raise TypeError, "wrong argument type #{enable.class} (expected true or false)"
        end
        if attribute.is_a?(String) then @native.set_attribute_enabled(attribute, flag)
        else @native.set_attribute_enabled_at(Lua.check_integer(attribute), flag)
        end
      end

      def attribute_enabled?(attribute)
        attribute.is_a?(String) ? @native.attribute_enabled?(attribute) : @native.attribute_enabled_at?(Lua.check_integer(attribute))
      end

      def attach_attribute(attribute, source, step = nil, attach = nil, startindex = nil)
        native_source = (source.is_a?(GraphicsBuffer) || source.is_a?(Mesh)) ? source.native : source
        @native.attach_attribute(attribute, native_source, step && EnumName.of(step), attach, startindex)
      end

      def detach_attribute(name)
        @native.detach_attribute(name)
      end

      def attached_attributes
        @native.attached_attributes
      end

      def vertex_buffer
        native = @native.vertex_buffer
        native && GraphicsBuffer.__send__(:from_native, native)
      end

      def flush
        @native.flush
      end

      def set_vertex_map(first = nil, *rest)
        if first.nil? && rest.empty?
          @native.clear_vertex_map
        elsif first.is_a?(Lota::Data)
          ArgumentCount.check(rest.size + 1, 2..3)
          @native.set_vertex_map_data(first.native, Mesh.__send__(:name_of, rest[0]), rest[1])
        else
          @native.set_vertex_map(ListArgument.values([first, *rest]))
        end
        nil
      end

      def vertex_map
        @native.vertex_map
      end

      def index_buffer=(buffer)
        raise TypeError, "wrong argument type #{buffer.class} (expected Lota::Graphics::GraphicsBuffer)" unless buffer.nil? || buffer.is_a?(GraphicsBuffer)

        @native.set_index_buffer(buffer&.native)
      end

      def index_buffer
        native = @native.index_buffer
        native && GraphicsBuffer.__send__(:from_native, native)
      end

      def texture=(texture)
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.nil? || texture.is_a?(Texture)

        @native.set_texture(texture&.native)
      end

      def texture
        native = @native.texture
        native && Texture.__send__(:from_native, native)
      end

      def draw_mode=(mode)
        @native.set_draw_mode(EnumName.of(mode))
      end

      def draw_mode
        @native.draw_mode.to_sym
      end

      def draw_range=(range)
        if range.nil?
          @native.set_draw_range
        else
          values = Array(range)
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2)" unless values.size == 2

          ArgumentCount.none_after(1, values.last.nil?) if values.first.nil?
          @native.set_draw_range(values.fetch(0), values.fetch(1))
        end
      end

      def draw_range
        @native.draw_range #: [Integer, Integer] | []
      end
    end
  end
end
