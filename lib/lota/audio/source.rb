# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Audio
    class Source < Object
      # Wraps a Source the engine made.
      private_class_method def self.from_native(native)
        source = allocate
        source.instance_variable_set(:@native, native)
        source
      end

      def self.new(source, type = nil, streamtype = (no_streamtype = true) && nil)
        case source
        when Sound::SoundData, Sound::Decoder then ArgumentCount.none_after(2, no_streamtype)
        end
        case source
        when Sound::SoundData then return from_native(Native::Audio.new_source_from_sound_data(source.__send__(:native)))
        when Sound::Decoder then return from_native(Native::Audio.new_source_from_decoder(source.__send__(:native)))
        end

        unless type.is_a?(Symbol) || Lua.text?(type)
          raise TypeError, "wrong argument type #{type.class} for type (expected Symbol)"
        end

        static = Native::Audio.source_type(EnumName.of(type)) == "static"
        unless Lua.text?(source) || source.is_a?(Filesystem::File) || source.is_a?(Lota::Data)
          raise TypeError,
            "wrong argument type #{source.class} (expected Lota::Sound::Decoder or Lota::Sound::SoundData)"
        end

        ArgumentCount.none_after(2, no_streamtype) if static || source.is_a?(Lota::Data)
        decoder = if source.is_a?(Lota::Data) then Sound::Decoder.new(source)
        else Sound::Decoder.new(source, Sound::Decoder::DEFAULT_BUFFER_SIZE, static ? :memory : streamtype)
        end
        return from_native(Native::Audio.new_source_from_decoder(decoder.__send__(:native))) unless static

        from_native(Native::Audio.new_source_from_sound_data(Sound::SoundData.new(decoder).__send__(:native)))
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
      end

      def play
        @native.play
      end

      def stop
        @native.stop
      end

      def pause
        @native.pause
      end

      def playing?
        @native.playing?
      end

      def pitch
        @native.pitch
      end

      def pitch=(pitch)
        @native.set_pitch(pitch)
      end

      def volume
        @native.volume
      end

      def volume=(volume)
        @native.set_volume(volume)
      end

      def looping?
        @native.looping?
      end

      def looping=(looping)
        @native.set_looping(looping)
      end

      def channel_count
        @native.channel_count
      end

      def position=(vector)
        x, y, z = Source.__send__(:numbers, vector, 2..3)
        @native.set_position(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
      end

      def position
        @native.position
      end

      def velocity=(vector)
        x, y, z = Source.__send__(:numbers, vector, 2..3)
        @native.set_velocity(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
      end

      def velocity
        @native.velocity
      end

      def direction=(vector)
        x, y, z = Source.__send__(:numbers, vector, 2..3)
        @native.set_direction(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
      end

      def direction
        @native.direction
      end

      def cone=(cone)
        inner, outer, volume, gain = Source.__send__(:numbers, cone, 2..4)
        @native.set_cone(Source.__send__(:number, inner), Source.__send__(:number, outer), Source.__send__(:number, volume, 0), Source.__send__(:number, gain, 1))
      end

      def cone
        @native.cone
      end

      def relative=(enable)
        @native.set_relative(enable)
      end

      def relative?
        @native.relative?
      end

      def volume_limits=(limits)
        least, greatest = Source.__send__(:numbers, limits, 2)
        @native.set_volume_limits(Source.__send__(:number, least), Source.__send__(:number, greatest))
      end

      def volume_limits
        @native.volume_limits
      end

      def attenuation_distances=(distances)
        reference, greatest = Source.__send__(:numbers, distances, 2)
        @native.set_attenuation_distances(Source.__send__(:number, reference), Source.__send__(:number, greatest))
      end

      def attenuation_distances
        @native.attenuation_distances
      end

      def rolloff=(rolloff)
        @native.set_rolloff(rolloff)
      end

      def rolloff
        @native.rolloff
      end

      def air_absorption=(factor)
        @native.set_air_absorption(factor)
      end

      def air_absorption
        @native.air_absorption
      end

      def seek(offset, unit = nil)
        @native.seek(offset, unit && EnumName.of(unit))
      end

      def tell(unit = nil)
        @native.tell(unit && EnumName.of(unit))
      end

      def duration(unit = nil)
        @native.duration(unit && EnumName.of(unit))
      end

      def free_buffer_count
        @native.free_buffer_count
      end

      def queue(samples, *region)
        if Pointer.pointer?(samples)
          pointer = samples #: Fiddle::Pointer
          return queue_pointer(pointer, region)
        end

        unless samples.is_a?(Sound::SoundData)
          raise TypeError, "wrong argument type #{samples.class} (expected Lota::Sound::SoundData or Fiddle::Pointer)"
        end

        ArgumentCount.check(region.size + 1, 1..3)
        region.each { |number| Source.__send__(:number, number) }
        offset, length = (region.size == 2) ? region : [0, region.first]
        @native.queue(samples.native, offset || 0, length)
      end

      # Queues the bytes +region+ describes, from the Fiddle::Pointer
      # +pointer+.
      private def queue_pointer(pointer, region)
        ArgumentCount.check(region.size + 1, 6)
        offset, length, samplerate, bitdepth, channels = region
        @native.queue_pointer(pointer.to_i, Lua.check_integer(offset), Lua.check_integer(length),
          Lua.check_integer(samplerate), Lua.check_integer(bitdepth), Lua.check_integer(channels))
      end

      def set_filter(*no_settings, **settings)
        ArgumentCount.none_after(0, no_settings.all?(&:nil?) && (no_settings.empty? || settings.empty?))
        @native.set_filter(Audio.__send__(:setting_pairs, settings))
      end

      def filter
        pairs = @native.filter
        pairs && Filter.__send__(:of, pairs)
      end

      def set_effect(name, enabled = nil, **filter)
        unless enabled.nil? || enabled == true || enabled == false
          raise TypeError, "wrong argument type #{enabled.class} (expected true or false)"
        end

        ArgumentCount.none_after(2, enabled.nil? || filter.empty?)
        @native.set_effect(name, enabled != false, Audio.__send__(:setting_pairs, filter))
      end

      def effect(name)
        set, pairs = @native.effect(name)
        pairs.is_a?(Array) ? [set == true, Filter.__send__(:of, pairs)] : [set == true]
      end

      def active_effects
        @native.active_effects
      end

      # The numbers of a writer of several values (rule 6 of
      # doc/contributors/design/translation.md), one value or an Array, of which
      # it reads +expected+.
      private_class_method def self.numbers(value, expected)
        ArgumentCount.written(value, expected)
      end

      # One of those numbers, as luaL_checknumber reads it, or as
      # luaL_optnumber reads it with +default+ when it is nil.
      private_class_method def self.number(value, default = nil)
        value = default if value.nil?
        Lua.check_number(value)
      end

      def get_type
        @native.get_type.to_sym
      end
    end
  end
end
