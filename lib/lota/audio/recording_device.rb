# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Audio
    class RecordingDevice < Object
      # Wraps a RecordingDevice the engine made.
      private_class_method def self.from_native(native)
        device = allocate
        device.instance_variable_set(:@native, native)
        device
      end

      def start(samples = (no_settings = true) && nil, samplerate = nil, bitdepth = nil, channels = nil)
        samples = Lua.check_integer(samples) unless no_settings

        @native.start(samples, samplerate, bitdepth, channels)
      end

      def stop
        sound(@native.stop)
      end

      def data
        sound(@native.data)
      end

      def sample_count
        @native.sample_count
      end

      def sample_rate
        @native.sample_rate
      end

      def bit_depth
        @native.bit_depth
      end

      def channel_count
        @native.channel_count
      end

      def name
        @native.name
      end

      def recording?
        @native.recording?
      end

      # The SoundData wrapping +native+, or +nil+.
      private def sound(native)
        native && Sound::SoundData.__send__(:from_native, native)
      end
    end
  end
end
