# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Video
    class VideoStream < Object
      # Wraps a VideoStream the engine made, in the one Ruby object it
      # has while that lives, as LÖVE pushes one Lua userdata for each.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        stream = allocate
        stream.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, stream)
        stream
      end

      def self.new(file)
        native = case file
        when String, Integer, Float then Native::Video.new_video_stream(file)
        when Filesystem::File then Native::Video.new_video_stream_from_file(file.__send__(:native))
        else raise TypeError, "wrong argument type #{file.class} (expected String or Lota::Filesystem::File)"
        end
        from_native(native)
      end

      def sync=(sync)
        case sync
        when Audio::Source then @native.set_sync_to_source(sync.__send__(:native))
        when VideoStream then @native.set_sync_to_stream(sync.native)
        when nil then @native.set_sync_to_delta
        else raise TypeError, not_a_sync(sync)
        end
      end

      # The message for a +sync+ that sync= cannot keep time by, as
      # luax_typerror words what LÖVE expected.
      private def not_a_sync(sync)
        "wrong argument type #{sync.class} (expected Lota::Audio::Source or Lota::Video::VideoStream or nil)"
      end

      def filename
        @native.filename
      end

      def play
        @native.play
      end

      def pause
        @native.pause
      end

      def seek(offset)
        @native.seek(offset)
      end

      def rewind
        @native.rewind
      end

      def tell
        @native.tell
      end

      def playing?
        @native.playing?
      end
    end
  end
end
