# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "filesystem/file"
require_relative "filesystem/file_data"
require_relative "filesystem/info"

module Lota
  module Filesystem
    def self.fused?
      Native::Filesystem.fused?
    end

    def self.fused=(fused)
      Native::Filesystem.set_fused(fused ? true : false)
    end

    def self.identity
      Native::Filesystem.identity
    end

    def self.identity=(identity)
      name, append = ArgumentCount.written(identity, 1..2) #: [text_or_number, bool?]
      Native::Filesystem.set_identity(name, append || false)
    end

    def self.save_directory
      Native::Filesystem.save_directory
    end

    def self.create_directory(name)
      Native::Filesystem.create_directory(name)
    end

    def self.remove(name)
      Native::Filesystem.remove(name)
    end

    def self.info(path, filtertype = nil)
      fields = Native::Filesystem.info(path, filtertype && EnumName.of(filtertype))
      return nil unless fields

      type, readonly, size, modtime = fields
      Info.new(type: type.to_sym, readonly:, size:, modtime:)
    end

    # :call-seq:
    #   read(filename, size = nil)
    #   read(container, filename, size = nil)
    def self.read(first, second = nil, third = (no_third = true) && nil)
      if second.is_a?(String)
        read_into(EnumName.of(first), second, third)
      else
        ArgumentCount.none_after(2, no_third)
        read_into(nil, Lua.check_text(first), second)
      end
    end

    # The results of the engine's read of +filename+ in +container+ (+nil+
    # for a String), with the engine's FileData wrapped.
    private_class_method def self.read_into(container, filename, size)
      case Native::Filesystem.read(filename, size || -1, container)
      in [Native::FileData => data, Integer => bytes] then [FileData.__send__(:from_native, data), bytes]
      in [String => contents, Integer => bytes] then [contents, bytes]
      in [nil, String => message] then [nil, message]
      end
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.load(name, mode = nil)
      source, mode_name = Native::Filesystem.load(name, mode && EnumName.of(mode))
      return [nil, mode_name] unless source

      # w_load raises luaL_error's message for a chunk Lua refuses as a
      # syntax error (wrap_Filesystem.cpp:796-797).
      binary = source.start_with?(BINARY_MAGIC)
      raise SyntaxError, "Syntax error: #{WRONG_MODE}\n" unless mode_name.include?(binary ? "b" : "t")

      [chunk(binary ? load_binary(source) : compile(source, Lua.text(name)))]
    end

    # The first bytes of a RubyVM::InstructionSequence#to_binary string,
    # which tell a binary file from text as the first byte of LuaJIT's
    # bytecode does.
    BINARY_MAGIC = "YARB".b
    private_constant :BINARY_MAGIC

    # +source+ compiled as the file +name+, or LÖVE's SyntaxError
    # (wrap_Filesystem.cpp:796-797) with Ruby's message. Ruby reads a file
    # of code as UTF-8 unless a magic comment says otherwise.
    private_class_method def self.compile(source, name)
      RubyVM::InstructionSequence.compile(source.force_encoding(Encoding::UTF_8), name)
    rescue SyntaxError => e
      raise SyntaxError, "Syntax error: #{e.message}\n"
    end

    # +source+, the bytes RubyVM::InstructionSequence#to_binary wrote, loaded
    # as LuaJIT loads bytecode, or LÖVE's SyntaxError with Ruby's message for
    # bytes this Ruby cannot load, such as an instruction sequence another
    # version compiled.
    private_class_method def self.load_binary(source)
      RubyVM::InstructionSequence.load_from_binary(source.b)
    rescue ArgumentError, TypeError, RuntimeError => e
      raise SyntaxError, "Syntax error: #{e.message}\n"
    end

    # SPDX-SnippetEnd

    # A Proc that runs +code+ at the top level with ARGV holding the
    # Proc's arguments, and gives the program's ARGV back after.
    private_class_method def self.chunk(code)
      lambda do |*arguments|
        argv = ARGV.dup
        ARGV.replace(arguments)
        begin
          code.eval
        ensure
          ARGV.replace(argv)
        end
      end
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2005-2026 Mike Pall
    # SPDX-License-Identifier: MIT

    # LuaJIT's message for a chunk its load mode refuses (v2.1,
    # src/lj_errmsg.h:115, raised by cpparser in src/lj_load.c:36-48).
    WRONG_MODE = "attempt to load chunk with wrong mode"
    private_constant :WRONG_MODE

    # SPDX-SnippetEnd

    #--
    def self.open_file(filename, mode)
      opened(Native::Filesystem.open_file(filename, EnumName.of(mode)))
    end

    def self.open_native_file(path, mode)
      opened(Native::Filesystem.open_native_file(path, EnumName.of(mode)))
    end

    def self.new_file(filename, mode = nil)
      Deprecation.mark("Lota::Filesystem.new_file", :function, :renamed, "Lota::Filesystem.open_file",
        where: Deprecation.where(caller_locations(1, 1)))
      opened(Native::Filesystem.open_file(filename, mode.nil? ? "c" : EnumName.of(mode)))
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.new_file_data(source, *name)
      raise ArgumentError, "wrong number of arguments (given #{name.size + 1}, expected 1..2)" if name.size > 1
      return file_data_of(source) if name.empty?

      bytes = case source
      when String, Integer, Float then Lua.text(source)
      when Lota::Data then source.string
      else raise TypeError, "wrong argument type #{source.class} (expected String or Lota::Data)"
      end
      filename = Lua.check_text(name.fetch(0))
      [FileData.__send__(:from_native, Native::Filesystem.new_file_data(bytes, filename))]
    end

    # SPDX-SnippetEnd

    # The FileData of +source+, a filename, a File, or a FileData, as
    # luax_getfiledata reads it when asked for an I/O error, in an Array
    # with nil and a message in its place when the file cannot be read.
    private_class_method def self.file_data_of(source)
      case source
      when String, Integer, Float
        case Native::Filesystem.new_file_data_of_file(source)
        in [Native::FileData => data] then [FileData.__send__(:from_native, data)]
        in [nil, String => message] then [nil, message]
        end
      when File
        case source.read(:data)
        in [FileData => data, Integer] then [data]
        in [nil, String => message] then [nil, message]
        end
      when FileData then [source]
      else raise TypeError, "wrong argument type #{source.class} (expected filename, File, or FileData)"
      end
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # The engine's Data of +source+, as luax_getdata reads it
    # (src/modules/filesystem/wrap_Filesystem.cpp:381-411) for every
    # function that takes a file or any Data, such as love.image's and
    # love.graphics's images: a String names a file in the game's folder or
    # its save directory, a Lota::Filesystem::File is read, and a Lota::Data
    # is used as it is.
    private_class_method def self.native_data(source)
      case source
      when String, Integer, Float then Native::Filesystem.file_data(source)
      when File then native_read(source)
      when Lota::Data then source.__send__(:native)
      else raise TypeError, "wrong argument type #{source.class} (expected filename, File, or Data)"
      end
    end

    # The engine's FileData of +source+, as luax_getfiledata reads it when
    # not asked for an I/O error (lines 332-379), for every function that
    # takes a file, such as love.font's and love.graphics.newShader's: a
    # String names a file, a Lota::Filesystem::File is read, and a
    # Lota::Filesystem::FileData is used as it is.
    private_class_method def self.native_file_data(source)
      case source
      when String, Integer, Float then Native::Filesystem.file_data(source)
      when File then native_read(source)
      when FileData then source.__send__(:native)
      else raise TypeError, "wrong argument type #{source.class} (expected filename, File, or FileData)"
      end
    end

    # The engine's FileData of what +file+ reads from where it is to its
    # end, as File::read reads it (src/modules/filesystem/File.cpp:39-75),
    # or LÖVE's message, as luaL_error raises it (wrap_Filesystem.cpp:
    # 353-366 and 402-407), when it reads none.
    private_class_method def self.native_read(file)
      data, message = file.read(:data)
      raise message.to_s unless data.is_a?(FileData)

      data.__send__(:native)
    end

    # SPDX-SnippetEnd

    # +results+, as Native::Filesystem.open_file and open_native_file give
    # them, as their Ruby methods return them: the Lota::Filesystem::File,
    # or +nil+ and LÖVE's message.
    private_class_method def self.opened(results)
      native = results.first
      native.is_a?(Native::File) ? [File.__send__(:from_native, native)] : [nil, results.last.to_s]
    end

    def self.write(filename, data, size = nil)
      case data
      when String, Integer, Float then Native::Filesystem.write_string(filename, data, size)
      when Lota::Data then Native::Filesystem.write_data(filename, data.__send__(:native), size)
      else raise TypeError, "wrong argument type #{data.class} (expected String or Lota::Data)"
      end
    end

    def self.lines(filename, &block)
      raise TypeError, "wrong argument type #{filename.class} (expected filename.)" unless Lua.text?(filename)

      reader = Native::Filesystem::Lines.new(filename)
      return enumerate_lines(reader) unless block

      enumerate_lines(reader, &block)
    end

    # The lines +reader+ reads, as an Enumerator, or each given to the
    # block, after which it returns +nil+.
    private_class_method def self.enumerate_lines(reader)
      lines = Enumerator.new do |yielder|
        while (line = reader.next_line)
          yielder << line
        end
      end
      return lines unless block_given?

      lines.each { |line| yield line }
      nil
    end

    def self.append(filename, data, size = nil)
      case data
      when String, Integer, Float then Native::Filesystem.append_string(filename, data, size)
      when Lota::Data then Native::Filesystem.append_data(filename, data.__send__(:native), size)
      else raise TypeError, "wrong argument type #{data.class} (expected String or Lota::Data)"
      end
    end

    def self.directory_items(dir)
      Native::Filesystem.directory_items(dir)
    end

    def self.real_directory(filename)
      Native::Filesystem.real_directory(filename) #: [String] | [nil, String]
    end

    def self.exists(path)
      Native::Filesystem.exists(path)
    end

    def self.mount(archive, *rest)
      case archive
      when FileData
        unless Lua.text?(rest[1])
          ArgumentCount.check(rest.size + 1, 2..3)
          return mount_data(archive, archive.filename, rest[0], rest[1])
        end

        ArgumentCount.check(rest.size + 1, 3..4)
        mount_data(archive, string!(rest[0]), rest[1], rest[2])
      when Lota::Data
        ArgumentCount.check(rest.size + 1, 3..4)
        mount_data(archive, string!(rest[0]), rest[1], rest[2])
      else
        ArgumentCount.check(rest.size + 1, 2..3)
        mount_archive(archive, rest[0], rest[1])
      end
    end

    # Mounts the archive named by +archive+, a String or a NativeFile's
    # filename, at +mountpoint+.
    private_class_method def self.mount_archive(archive, mountpoint, append)
      path = (Native::Filesystem.native_file_name(archive.__send__(:native)) if archive.is_a?(File)) || string!(archive)
      Native::Filesystem.mount_archive(path, string!(mountpoint), optboolean(append))
    end

    # Mounts +data+ as the archive +archivename+ at +mountpoint+.
    private_class_method def self.mount_data(data, archivename, mountpoint, append)
      Native::Filesystem.mount_data(data.__send__(:native), archivename, string!(mountpoint), optboolean(append))
    end

    # +value+, a String, or a TypeError, as luaL_checkstring raises for
    # anything else.
    private_class_method def self.string!(value)
      Lua.check_text(value)
    end

    # +value+ when it is true or false, and +false+ for anything else, as
    # luax_optboolean (src/common/runtime.cpp:270-275) reads it with a
    # default of false.
    private_class_method def self.optboolean(value)
      value == true
    end

    def self.unmount(archive)
      case archive
      when Lota::Data then Native::Filesystem.unmount_data(archive.__send__(:native))
      else Native::Filesystem.unmount_archive(string!(archive))
      end
    end

    def self.mount_full_path(fullpath, mountpoint, permissions = nil, append = false)
      Native::Filesystem.mount_full_path(fullpath, mountpoint, permissions && EnumName.of(permissions),
        optboolean(append))
    end

    def self.unmount_full_path(fullpath)
      Native::Filesystem.unmount_full_path(fullpath)
    end

    def self.mount_common_path(commonpath, mountpoint, permissions = nil, append = false)
      Native::Filesystem.mount_common_path(EnumName.of(commonpath), mountpoint, permissions && EnumName.of(permissions),
        optboolean(append))
    end

    def self.unmount_common_path(commonpath)
      Native::Filesystem.unmount_common_path(EnumName.of(commonpath))
    end

    def self.full_common_path(commonpath)
      Native::Filesystem.full_common_path(EnumName.of(commonpath))
    end

    def self.source
      Native::Filesystem.source
    end

    def self.source_base_directory
      Native::Filesystem.source_base_directory
    end

    def self.working_directory
      Native::Filesystem.working_directory
    end

    def self.user_directory
      Native::Filesystem.user_directory
    end

    def self.appdata_directory
      Native::Filesystem.appdata_directory
    end

    def self.executable_path
      Native::Filesystem.executable_path
    end

    def self.canonicalize_real_path(path)
      Native::Filesystem.canonicalize_real_path(path)
    end

    def self.symlinks_enabled?
      Native::Filesystem.symlinks_enabled?
    end

    def self.symlinks_enabled=(enable)
      Native::Filesystem.set_symlinks_enabled(enable)
    end

    def self.require_path
      Native::Filesystem.require_path
    end

    def self.require_path=(path)
      Native::Filesystem.set_require_path(path)
    end

    def self.c_require_path
      Native::Filesystem.c_require_path
    end

    def self.c_require_path=(path)
      Native::Filesystem.set_c_require_path(path)
    end
  end
end
