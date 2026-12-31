# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Sound
    class SoundData < Data
      # Wraps a SoundData the engine made.
      private_class_method def self.from_native(native)
        sound_data = allocate
        sound_data.instance_variable_set(:@native, native)
        sound_data.freeze
      end

      def self.new(source, second = (no_second = true) && nil, third = (no_third = true) && nil,
        channels = (no_channels = true) && nil
      )
        samples = Lua.number(source)
        return silence(samples, second, third && Lua.check_number(third), channels) if samples

        ArgumentCount.none_after(3, no_channels)
        decoder = if source.is_a?(Decoder)
          ArgumentCount.none_after(1, no_second)
          source
        elsif no_third
          Decoder.new(source, second)
        else
          Decoder.new(source, second, third)
        end
        from_native(Native::Sound.new_sound_data_from_decoder(decoder.__send__(:native)))
      end

      # The silence form of ::new, with LÖVE's defaults for what is left
      # out (wrap_Sound.cpp:93-96).
      private_class_method def self.silence(samples, sample_rate, bit_depth, channels)
        from_native(Native::Sound.new_sound_data(samples, sample_rate || 44_100, bit_depth || 16, channels || 2))
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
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

      def sample_count
        @native.sample_count
      end

      def duration
        @native.duration
      end

      def sample(i, channel = nil)
        @native.sample(i, channel)
      end

      def sample=(arguments)
        unless arguments.size.between?(2, 3)
          raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 2..3)"
        end

        # SoundData:setSample takes a nil sample to mean that the value
        # before it is the sample (wrap_SoundData.lua:99-105).
        arguments = arguments.first(2) if arguments.size == 3 && arguments.last.nil?
        @native.set_sample(arguments)
      end

      def copy_from(source, source_start, count, destination_start = 0)
        @native.copy_from(source.native, source_start, count, destination_start)
      end

      def slice(start, length = -1)
        SoundData.__send__(:from_native, @native.slice(start, length))
      end
    end
  end
end
