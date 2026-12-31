# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Video < Object
      # Wraps a Video the engine made, in the one Ruby object it has while
      # that lives.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        video = allocate
        video.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, video)
        video
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib
      #
      # Ported from graphics.newVideo
      # (vendor/love/src/modules/graphics/wrap_Graphics.lua:30-52) and the Video
      # methods of wrap_Video.lua (lines 28-56), and changed to take the
      # settings table as keywords (rule 10 of
      # doc/contributors/design/translation.md).

      #--
      def self.new(file, *no_settings, audio: nil, dpiscale: nil)
        ArgumentCount.none_after(1, no_settings.all?(&:nil?))
        Native::Graphics.check_created
        stream = file.is_a?(Lota::Video::VideoStream) ? file : Lota::Video::VideoStream.new(file)
        video = from_native(Native::Graphics.new_video(stream.__send__(:native), dpiscale.nil? ? 1.0 : dpiscale))
        source = audio_source(video, audio)
        if source
          video.source = source
        elsif audio == true
          raise(Lota.audio ? "Video had no audio track" : "Lota::Audio was not loaded")
        else
          video.stream.sync = nil
        end
        video
      end

      # The Source that plays +video+'s sound, or +nil+ where +audio+ is
      # false, Lota::Audio is not open, or the file has none, which LÖVE
      # finds by trying to make one with pcall.
      private_class_method def self.audio_source(video, audio)
        return nil if audio == false || !Lota.audio

        begin
          Audio::Source.new(video.stream.filename, :stream, :file)
        rescue
          nil
        end
      end

      def source=(source)
        unless source.nil? || source.is_a?(Audio::Source)
          raise TypeError, "wrong argument type #{source.class} (expected Lota::Audio::Source)"
        end

        @native.set_source(source&.__send__(:native))
        stream.sync = source
      end

      def play
        stream.play
      end

      def pause
        stream.pause
      end

      def seek(offset)
        stream.seek(offset)
      end

      def rewind
        stream.rewind
      end

      def tell
        stream.tell
      end

      def playing?
        stream.playing?
      end

      # SPDX-SnippetEnd

      #--
      def stream
        Lota::Video::VideoStream.__send__(:from_native, @native.stream)
      end

      def source
        native = @native.source
        native && Audio::Source.__send__(:from_native, native)
      end

      def width
        @native.width
      end

      def height
        @native.height
      end

      def dimensions
        @native.dimensions
      end

      def pixel_width
        @native.pixel_width
      end

      def pixel_height
        @native.pixel_height
      end

      def pixel_dimensions
        @native.pixel_dimensions
      end

      def filter=(filter)
        min, mag, anisotropy = ArgumentCount.written(filter, 1..3)
        anisotropy = Lua.opt_number(anisotropy, 1)
        @native.set_filter(EnumName.of(min), mag && EnumName.of(mag), anisotropy)
      end

      def filter
        min, mag, anisotropy = @native.filter
        [min.to_sym, mag.to_sym, anisotropy]
      end
    end
  end
end
