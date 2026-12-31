# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Sound
    class Decoder < Object
      DEFAULT_BUFFER_SIZE = 16_384

      # Wraps a Decoder the engine made.
      private_class_method def self.from_native(native)
        decoder = allocate
        decoder.instance_variable_set(:@native, native)
        decoder
      end

      def self.new(file, buffer_size = DEFAULT_BUFFER_SIZE, type = (no_type = true) && nil)
        ArgumentCount.none_after(2, no_type) if file.is_a?(Lota::Data)
        buffer_size = DEFAULT_BUFFER_SIZE if buffer_size.nil?
        native = case file
        when String, Integer, Float then Native::Sound.new_decoder(file, buffer_size, type && EnumName.of(type))
        when Filesystem::File
          Native::Sound.new_decoder_from_file_object(file.__send__(:native), buffer_size, type && EnumName.of(type))
        when Lota::Data then Native::Sound.new_decoder_from_data(file.__send__(:native), buffer_size)
        else raise TypeError, "wrong argument type #{file.class} (expected Stream)"
        end
        from_native(native)
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
      end

      def decode
        native = @native.decode
        native && SoundData.__send__(:from_native, native)
      end

      def seek(offset)
        @native.seek(offset)
      end

      def channel_count
        @native.channel_count
      end

      def bit_depth
        @native.bit_depth
      end

      def sample_rate
        @native.sample_rate
      end

      def duration
        @native.duration
      end
    end
  end
end
