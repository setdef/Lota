# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Shader < Object
      class BufferFormat < ::Data.define(:name, :format, :arraylength)
        include Lota::Record
      end

      # Wraps a Shader the engine made. The same engine shader always comes
      # back as the same Ruby object, so the one Lota::Graphics.shader
      # returns is the one that was set.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        shader = allocate
        shader.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, shader)
        shader
      end

      # :call-seq:
      #   new(first, second = nil, defines: nil, debugname: nil, write: nil)
      def self.new(first, second = nil, defines: nil, debugname: nil, write: nil)
        stages, pairs, name = source(first, second, defines, debugname)
        native = begin
          Native::Graphics.new_shader(stages, name, pairs, write ? true : false)
        rescue RuntimeError => e
          raise e.exception(transform_glsl_error_messages(e.message))
        end
        mark_deprecated_uses(native, Deprecation.where(caller_locations(1, 1)))
        from_native(native)
      end

      # Compiles a compute shader for ComputeShader.new, matching
      # love.graphics.newComputeShader
      # (src/modules/graphics/wrap_Graphics.cpp, w_newComputeShader), as new
      # does a shader; +where+ is where a notice says it was made.
      private_class_method def self.compute(first, second, where, defines: nil, debugname: nil, write: nil)
        stages, pairs, name = source(first, second, defines, debugname)
        native = begin
          Native::Graphics.new_compute_shader(stages, name, pairs, write ? true : false)
        rescue RuntimeError => e
          raise e.exception(transform_glsl_error_messages(e.message))
        end
        mark_deprecated_uses(native, where)
        from_native(native)
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # w_getShaderSource (src/modules/graphics/wrap_Graphics.cpp:
      # 1502-1628), for Shader.new and Lota::Graphics.validate_shader: the
      # sources of +first+ and +second+, each read from its file or its
      # FileData, +defines+ as pairs of Strings, and +debugname+, empty
      # when nil.
      private_class_method def self.source(first, second, defines, debugname)
        Native::Graphics.check_created
        stages = [first, second].filter_map { |argument| source_of(argument) }
        raise TypeError, "wrong argument type #{first.class} (expected String)" if stages.empty?

        [stages, defines_of(defines), debugname_of(debugname)]
      end

      # One source argument (lines 1490-1530): its file's contents, when it
      # names a file, or is a File or a FileData, which luax_getfiledata
      # reads; nil for anything else, which LÖVE passes over.
      private_class_method def self.source_of(argument)
        case argument
        when String, Integer, Float then file_source(Lua.text(argument))
        when Filesystem::FileData then argument.string
        when Filesystem::File then Filesystem::FileData.__send__(:from_native, Filesystem.__send__(:native_file_data, argument)).string
        end
      end

      # A String source: the contents of the file it names, or the String
      # itself, as LÖVE reads it (lines 1503-1529).
      private_class_method def self.file_source(code)
        if Filesystem.info(code)
          contents, message = Filesystem.read(code)
          raise message.to_s unless contents

          return contents
        end
        raise "Could not open file #{code}. Does not exist." if file_name?(code)

        code
      end

      # Whether a String that names no file looks like a file's name, for
      # LÖVE's nicer error (lines 1520-1528): short, on one line, with an
      # extension that has no semicolon or space.
      private_class_method def self.file_name?(code)
        return false unless code.bytesize.between?(1, 63) && !code.include?("\n")

        _name, dot, rest = code.partition(".")
        !dot.empty? && !rest.match?(/[; ]/)
      end

      # The defines field (lines 1547-1582): an Array's names define
      # nothing, and a Hash's String or Symbol names a value, which LÖVE
      # turns into a String as Lua does.
      private_class_method def self.defines_of(defines)
        case defines
        when nil then []
        when Array then defines.map { |name| [define_name(name), ""] }
        when Hash then defines.map { |name, value| [define_name(name), define_value(value)] }
        else raise ArgumentError, "expected 'defines' field to be a table"
        end
      end

      # A define's name, which must be a String, or a Symbol as a Ruby
      # Hash's key writes one.
      private_class_method def self.define_name(name)
        case name
        when String then name
        when Symbol then name.name
        else raise ArgumentError, "all fields in the 'defines' table must use string keys."
        end
      end

      # A define's value as the String LÖVE passes the compiler.
      private_class_method def self.define_value(value)
        case value
        when true then "1"
        when false then "0"
        when String, Integer, Float then Lua.text(value)
        else raise ArgumentError, "'defines' table values must be strings, numbers, or booleans."
        end
      end

      # The debugname option, luax_checkstring'd, or empty when nil.
      private_class_method def self.debugname_of(debugname)
        case debugname
        when nil then ""
        when String, Integer, Float then Lua.text(debugname)
        else raise TypeError, "wrong argument type #{debugname.class} for debugname (expected String)"
        end
      end

      # The deprecated uses w_newShader marks (wrap_Graphics.cpp:
      # 1639-1647), where the game called Shader.new, as luaL_where gives
      # it for level 1.
      private_class_method def self.mark_deprecated_uses(native, where)
        if native.deprecated_texture_functions?
          Deprecation.mark("texture2D() or texture3D() or textureCube() function calls in shader code", :custom,
            :replaced, "texture() function calls", where:)
        end
        if native.deprecated_texture_uniform?
          Deprecation.mark("'texture' uniform variable name in shader code", :custom, :noreplacement, "", where:)
        end
        unset = native.unset_vertex_input_locations
        return if unset.empty?

        Deprecation.mark("vertex input attribute(s) #{unset} without a 'location' layout qualifier in shader code",
          :custom, :replaced, "layout(location = #) qualifier for vertex inputs", where:)
      end

      # The message of a shader that does not compile, its lines from each
      # driver's format rewritten as "Line n: what: message", ported from
      # _transformGLSLErrorMessages (src/modules/graphics/
      # wrap_Graphics.lua:99-132), which w_newShader calls on the message
      # before raising it. A Lua pattern's %a is an ASCII letter, %w an
      # ASCII letter or digit, and %d, %s, and . as in Ruby's own.
      private_class_method def self.transform_glsl_error_messages(message)
        shadertype = message[/Cannot compile ([A-Za-z]+) shader code/, 1]
        compiling = !shadertype.nil?
        shadertype ||= message[/Error validating ([A-Za-z]+) shader/, 1]
        return message unless shadertype

        lines = ["#{compiling ? 'Cannot compile ' : 'Error validating '}#{shadertype} shader code:"]
        message.scan(/[^\n]+/) do |line|
          error_line = glsl_error_line(line.to_s)
          lines << error_line if error_line
        end
        # did not match any known error messages
        return message if lines.size == 1

        lines.join("\n")
      end

      # One line of a driver's message, rewritten, or nil when it is none
      # LÖVE recognizes.
      private_class_method def self.glsl_error_line(line)
        # nvidia: 0(<linenumber>) : error/warning [NUMBER]: <error message>
        linenumber, what, text = line.match(/\A0\((\d+)\)\s*:\s*([A-Za-z0-9]+)[^:]+:\s*(.+)\z/)&.captures
        # AMD: ERROR 0:<linenumber>: error/warning(#[NUMBER]) [ERRORNAME]: <errormessage>
        linenumber, what, text = line.match(/\A[A-Za-z0-9]+: 0:(\d+):\s*([A-Za-z0-9]+)\([^)]+\)\s*(.+)\z/)&.captures unless linenumber
        # macOS (?): ERROR: 0:<linenumber>: <errormessage>
        what, linenumber, text = line.match(/\A([A-Za-z0-9]+): \d+:(\d+): (.+)\z/)&.captures unless linenumber
        what = line if !linenumber && line.start_with?("ERROR:")
        return "Line #{linenumber.to_i}: #{what}: #{text}" if linenumber && what && text

        what
      end

      # SPDX-SnippetEnd

      #--
      def warnings
        native.warnings
      end

      def send(name, *values)
        native.send_values(name, values.map { |value| native_value(value) })
        nil
      end

      def send_color(name, *colors)
        native.send_color(name, colors.map { |value| native_value(value) })
      end

      def buffer_format(name)
        native.buffer_format(name).map do |member, format, arraylength|
          BufferFormat.new(name: member, format: format.to_sym, arraylength:)
        end
      end

      def uniform?(name)
        native.uniform?(name)
      end

      def stage?(stage)
        native.stage?(EnumName.of(stage))
      end

      def local_threadgroup_size
        native.local_threadgroup_size #: [Integer, Integer, Integer] | [nil]
      end

      def debug_name
        native.debug_name
      end

      # What the engine reads of a value send passes: an engine object for
      # Lota's objects, and a layout's name as a String.
      private def native_value(value)
        case value
        when Symbol then value.name
        when Texture, GraphicsBuffer, Math::Transform, Lota::Data then value.native
        else value
        end
      end
    end
  end
end
