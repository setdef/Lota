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
    # Translated from LÖVE's Thread (src/modules/thread/wrap_LuaThread.cpp
    # and LuaThread.cpp) and love.thread.newThread (wrap_ThreadModule.cpp,
    # w_newThread).

    #--
    class Thread < Object
      # Wraps a Thread the engine made.
      private_class_method def self.from_native(native)
        thread = allocate
        thread.instance_variable_set(:@native, native)
        thread.freeze
      end

      def self.new(code)
        name, source = source(code)
        from_native(Native::Thread.new_thread(name, source))
      end

      # The name, as LÖVE gives a thread, and code, as a String, of the
      # thread +code+ makes (new).
      private_class_method def self.source(code)
        case code
        when Integer, Float then source(Lua.text(code))
        when String
          return ["@string", code] if code.bytesize >= 1024 || code.include?("\n")

          [chunk_name(code), Filesystem::FileData.__send__(:from_native, Native::Filesystem.file_data(code)).string]
        when Filesystem::File
          _, text = source(code.read(:data).first)
          [chunk_name(code.filename), text]
        when Filesystem::FileData then ["@#{code.filename}", code.string]
        when Lota::Data then ["Thread code", code.string]
        else raise TypeError, "wrong argument type #{code.class} (expected Lota::Data)"
        end
      end

      # The name of the chunk of the file +filename+ of the game's, as
      # LÖVE names it, "@" and the file's name (w_newThread,
      # wrap_ThreadModule.cpp:70). Lua shows that name as the file; Ruby
      # needs the file's real path for +__FILE__+, +__dir__+, and
      # +require_relative+, so it is the path the game's folder or save
      # directory holds the file at, or, for a file in an archive, the
      # path of its copy in the folder Lota::Archive unpacked the archive
      # into, or the name alone for one in any other archive, which has
      # none.
      private_class_method def self.chunk_name(filename)
        directory, = Filesystem.real_directory(filename)
        directory = Archive.unpacked(directory) || directory if directory
        path = directory && ::File.join(directory, filename)
        "@#{(path && ::File.file?(path)) ? path : filename}"
      end

      def start(*arguments)
        values = arguments.each.with_index(1).map do |argument, position|
          Message.share(argument, position, "start", Message::START_EXPECTED)
        end
        return false unless native.begin

        Body.start(self, Ractor.make_shareable(values))
        true
      end

      def wait
        native.wait
        nil
      end

      def error
        native.error
      end

      def running?
        native.running?
      end
    end

    # SPDX-SnippetEnd
  end
end
