# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Audio
    # A sound the game can play, matching LÖVE's Source class
    # (src/modules/audio/Source.h).
    #
    # A short sound effect is decoded whole when it is made, so it starts
    # at once each time it plays: a <tt>:static</tt> Source. Music is long,
    # so it is decoded a little at a time while it plays: a
    # <tt>:stream</tt> Source. A Source plays one sound at a time; playing
    # it again while it plays does nothing.
    #
    # === Example
    #
    #   music = Lota::Audio::Source.new("music/theme.ogg", :stream)
    #   music.looping = true
    #   music.play
    class Source < Object
      # Wraps a Source the engine made. :nodoc:
      private_class_method def self.from_native(native)
        source = allocate
        source.instance_variable_set(:@native, native)
        source
      end

      # Makes a Source, matching love.audio.newSource
      # (src/modules/audio/wrap_Audio.cpp, w_newSource).
      #
      # [source] What it plays: a String path of a sound file, found in the
      #   game's folder or its save directory (a WAVE, Ogg Vorbis, MP3,
      #   FLAC, or tracker module file), a Lota::Filesystem::File, or any
      #   other Lota::Data holding one, such as a
      #   Lota::Filesystem::FileData, each of which needs +type+; a
      #   Lota::Sound::SoundData, whose samples it plays as a
      #   <tt>:static</tt> Source; or a Lota::Sound::Decoder, which it
      #   streams.
      # [type] Symbol <tt>:static</tt>, which decodes the whole file now,
      #   or <tt>:stream</tt>, which decodes it as it plays (rule 9 of
      #   doc/contributors/design/translation.md). A SoundData or a Decoder
      #   needs none, and one given after it is ignored, as LÖVE ignores
      #   it.
      # [streamtype] For a <tt>:stream</tt> Source from a file, how its
      #   Decoder reads the file: <tt>:file</tt>, as it plays, by default,
      #   or <tt>:memory</tt>, all of it first, as Lota::Sound::Decoder.new
      #   takes it.
      #
      # A file becomes a Decoder through Lota::Sound::Decoder.new, and a
      # static one's Decoder a SoundData through
      # Lota::Sound::SoundData.new, as LÖVE converts them with love.sound.
      #
      # Raises ArgumentError, with LÖVE's message, for a +type+ LÖVE does
      # not know, and for a +streamtype+ given for any other Source; TypeError for a +source+ of another kind, or a file with
      # no +type+; and RuntimeError for <tt>:queue</tt>, for a file the
      # engine cannot open or decode, and when the audio or the sound
      # module is not open.
      #
      # === Examples
      #
      #   Lota::Audio::Source.new("sounds/click.wav", :static)
      #
      #   beep = Lota::Sound::SoundData.new(4410, 44_100, 16, 1)
      #   Lota::Audio::Source.new(beep).get_type # => :static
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

      # Makes this Source, a copy of +source+ by Ruby's +clone+ or +dup+,
      # LÖVE's copy, matching Source:clone
      # (src/modules/audio/wrap_Source.cpp, w_Source_clone): a new Source
      # of the same sound, stopped, with +source+'s pitch, volume,
      # looping, and other settings, which it then keeps apart from
      # +source+'s (doc/contributors/design/translation.md). A streaming
      # Source's copy streams the file again from its start.
      #
      # === Example
      #
      #   echo = source.clone
      #   echo.volume = 0.5
      #   source.volume # => 1.0
      def initialize_copy(source)
        super
        @native = source.native.clone
      end

      # Plays the Source from where it is, matching Source:play
      # (src/modules/audio/wrap_Source.cpp, w_Source_play).
      #
      # Returns +true+ when it started, and +false+ when it could not, as
      # when every one of the engine's voices is busy.
      #
      # === Example
      #
      #   source.play # => true
      def play
        @native.play
      end

      # Stops the Source, so that it plays from its beginning next time,
      # matching Source:stop (src/modules/audio/wrap_Source.cpp,
      # w_Source_stop).
      #
      # === Example
      #
      #   source.stop
      def stop
        @native.stop
      end

      # Pauses the Source, so that it plays on from where it stopped next
      # time, matching Source:pause (src/modules/audio/wrap_Source.cpp,
      # w_Source_pause).
      #
      # === Example
      #
      #   source.pause
      def pause
        @native.pause
      end

      # Whether the Source is playing, matching Source:isPlaying
      # (src/modules/audio/wrap_Source.cpp, w_Source_isPlaying).
      #
      # === Example
      #
      #   source.playing? # => false
      def playing?
        @native.playing?
      end

      # How fast the Source plays, as a Float: 1 as recorded, 2 twice as
      # fast and an octave higher, matching Source:getPitch
      # (src/modules/audio/wrap_Source.cpp, w_Source_getPitch).
      #
      # === Example
      #
      #   source.pitch # => 1.0
      def pitch
        @native.pitch
      end

      # Sets how fast the Source plays, matching Source:setPitch
      # (src/modules/audio/wrap_Source.cpp, w_Source_setPitch).
      #
      # [pitch] Float or Integer, more than 0: 1 as recorded, 0.5 half as
      #   fast and an octave lower.
      #
      # Raises RuntimeError, with LÖVE's message, for NaN, 0, a negative
      # number, or infinity.
      #
      # === Example
      #
      #   source.pitch = 0.5
      def pitch=(pitch)
        @native.set_pitch(pitch)
      end

      # How loud the Source plays, as a Float, matching Source:getVolume
      # (src/modules/audio/wrap_Source.cpp, w_Source_getVolume).
      #
      # === Example
      #
      #   source.volume # => 1.0
      def volume
        @native.volume
      end

      # Sets how loud the Source plays, matching Source:setVolume
      # (src/modules/audio/wrap_Source.cpp, w_Source_setVolume).
      #
      # [volume] Float or Integer, 0 for silence and 1 as recorded.
      #
      # === Example
      #
      #   source.volume = 0.25
      def volume=(volume)
        @native.set_volume(volume)
      end

      # Whether the Source starts again from its beginning when it ends,
      # matching Source:isLooping (src/modules/audio/wrap_Source.cpp,
      # w_Source_isLooping).
      #
      # === Example
      #
      #   source.looping? # => false
      def looping?
        @native.looping?
      end

      # Sets whether the Source starts again from its beginning when it
      # ends, matching Source:setLooping
      # (src/modules/audio/wrap_Source.cpp, w_Source_setLooping).
      #
      # [looping] +true+ or +false+.
      #
      # Raises TypeError for anything else.
      #
      # === Example
      #
      #   music.looping = true
      def looping=(looping)
        @native.set_looping(looping)
      end

      # How many channels the Source's sound has, as an Integer: 1 for
      # mono, 2 for stereo, matching Source:getChannelCount
      # (src/modules/audio/wrap_Source.cpp, w_Source_getChannelCount).
      #
      # === Example
      #
      #   source.channel_count # => 1
      def channel_count
        @native.channel_count
      end

      # Sets the Source's position in space, in the units the listener's position is in, matching Source:setPosition
      # (src/modules/audio/wrap_Source.cpp, w_Source_setPosition): x, y, and
      # optionally z, 0 by default, as an Array (rule 6 of
      # doc/contributors/design/translation.md).
      #
      # LÖVE places only a mono Source in space; a stereo one raises
      # RuntimeError with LÖVE's message, as LÖVE does. Raises TypeError for
      # a value that is not a number.
      #
      # === Example
      #
      #   steps.position = 120, 40
      def position=(vector)
        x, y, z = Source.__send__(:numbers, vector, 2..3)
        @native.set_position(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
      end

      # The Source's position in space, in the units the listener's position is
      # in, as an Array of three Floats (rule 4 of
      # doc/contributors/design/translation.md), matching Source:getPosition
      # (src/modules/audio/wrap_Source.cpp, w_Source_getPosition). A stereo
      # Source raises RuntimeError.
      #
      # === Example
      #
      #   x, y, z = steps.position
      def position
        @native.position
      end

      # Sets the Source's velocity, which the Doppler effect reads, matching Source:setVelocity
      # (src/modules/audio/wrap_Source.cpp, w_Source_setVelocity): x, y, and
      # optionally z, 0 by default, as an Array (rule 6 of
      # doc/contributors/design/translation.md).
      #
      # LÖVE places only a mono Source in space; a stereo one raises
      # RuntimeError with LÖVE's message, as LÖVE does. Raises TypeError for
      # a value that is not a number.
      #
      # === Example
      #
      #   car.velocity = 30, 0, 0
      def velocity=(vector)
        x, y, z = Source.__send__(:numbers, vector, 2..3)
        @native.set_velocity(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
      end

      # The Source's velocity, which the Doppler effect reads, as an Array of
      # three Floats (rule 4 of doc/contributors/design/translation.md),
      # matching Source:getVelocity (src/modules/audio/wrap_Source.cpp,
      # w_Source_getVelocity). A stereo Source raises RuntimeError.
      #
      # === Example
      #
      #   x, y, z = steps.velocity
      def velocity
        @native.velocity
      end

      # Sets the Source's direction, which its cone points along, matching Source:setDirection
      # (src/modules/audio/wrap_Source.cpp, w_Source_setDirection): x, y, and
      # optionally z, 0 by default, as an Array (rule 6 of
      # doc/contributors/design/translation.md).
      #
      # LÖVE places only a mono Source in space; a stereo one raises
      # RuntimeError with LÖVE's message, as LÖVE does. Raises TypeError for
      # a value that is not a number.
      #
      # === Example
      #
      #   speaker.direction = 0, 1, 0
      def direction=(vector)
        x, y, z = Source.__send__(:numbers, vector, 2..3)
        @native.set_direction(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
      end

      # The Source's direction, which its cone points along, as an Array of
      # three Floats (rule 4 of doc/contributors/design/translation.md),
      # matching Source:getDirection (src/modules/audio/wrap_Source.cpp,
      # w_Source_getDirection). A stereo Source raises RuntimeError.
      #
      # === Example
      #
      #   x, y, z = steps.direction
      def direction
        @native.direction
      end

      # Sets the Source's cone, matching Source:setCone
      # (src/modules/audio/wrap_Source.cpp, w_Source_setCone): the Float
      # inner and outer angles, in radians, then optionally the volume
      # outside the outer angle (0 by default) and its high-frequency gain
      # (1 by default), as an Array (rule 6 of
      # doc/contributors/design/translation.md).
      #
      # A stereo Source raises RuntimeError with LÖVE's message.
      #
      # === Example
      #
      #   speaker.cone = 0, Math::PI / 2, 0.2
      def cone=(cone)
        inner, outer, volume, gain = Source.__send__(:numbers, cone, 2..4)
        @native.set_cone(Source.__send__(:number, inner), Source.__send__(:number, outer), Source.__send__(:number, volume, 0), Source.__send__(:number, gain, 1))
      end

      # The cone's inner and outer angles, outer volume, and outer
      # high-frequency gain, as an Array of Floats (rule 4 of
      # doc/contributors/design/translation.md), matching Source:getCone
      # (src/modules/audio/wrap_Source.cpp, w_Source_getCone).
      #
      # === Example
      #
      #   inner, outer, volume, gain = speaker.cone
      def cone
        @native.cone
      end

      # Sets whether the Source's position, velocity, and direction are
      # relative to the listener, matching Source:setRelative
      # (src/modules/audio/wrap_Source.cpp, w_Source_setRelative).
      #
      # A relative Source at (0, 0, 0) plays where the listener is,
      # wherever the listener moves. A stereo Source raises RuntimeError,
      # and +enable+ that is not +true+ or +false+ TypeError.
      #
      # === Example
      #
      #   footsteps.relative = true
      def relative=(enable)
        @native.set_relative(enable)
      end

      # Whether the Source is relative to the listener, matching
      # Source:isRelative (src/modules/audio/wrap_Source.cpp,
      # w_Source_isRelative).
      #
      # === Example
      #
      #   footsteps.relative? # => false
      def relative?
        @native.relative?
      end

      # Sets the Source's least and greatest volume, matching
      # Source:setVolumeLimits (src/modules/audio/wrap_Source.cpp,
      # w_Source_setVolumeLimits), as an Array of two Floats (rule 6 of
      # doc/contributors/design/translation.md), which bound the volume distance
      # and cones leave it.
      #
      # Raises RuntimeError with LÖVE's message for a least volume outside
      # 0 to 1 or a negative greatest.
      #
      # === Example
      #
      #   engine.volume_limits = 0.1, 1
      def volume_limits=(limits)
        least, greatest = Source.__send__(:numbers, limits, 2)
        @native.set_volume_limits(Source.__send__(:number, least), Source.__send__(:number, greatest))
      end

      # The least and greatest volume, as an Array of two Floats (rule 4 of
      # doc/contributors/design/translation.md), matching Source:getVolumeLimits
      # (src/modules/audio/wrap_Source.cpp, w_Source_getVolumeLimits).
      #
      # === Example
      #
      #   least, greatest = engine.volume_limits # => [0.0, 1.0]
      def volume_limits
        @native.volume_limits
      end

      # Sets the distances the Source's volume falls between, matching
      # Source:setAttenuationDistances (src/modules/audio/wrap_Source.cpp,
      # w_Source_setAttenuationDistances): the Float reference distance,
      # within which it plays at full volume, and the greatest distance,
      # beyond which it falls no further, as an Array (rule 6 of
      # doc/contributors/design/translation.md).
      #
      # How the volume falls between them is Lota::Audio.distance_model.
      # Raises RuntimeError with LÖVE's message for a negative distance,
      # and for a stereo Source.
      #
      # === Example
      #
      #   campfire.attenuation_distances = 50, 400
      def attenuation_distances=(distances)
        reference, greatest = Source.__send__(:numbers, distances, 2)
        @native.set_attenuation_distances(Source.__send__(:number, reference), Source.__send__(:number, greatest))
      end

      # The reference and greatest distances, as an Array of two Floats
      # (rule 4 of doc/contributors/design/translation.md), matching
      # Source:getAttenuationDistances (src/modules/audio/wrap_Source.cpp,
      # w_Source_getAttenuationDistances).
      #
      # === Example
      #
      #   reference, greatest = campfire.attenuation_distances
      def attenuation_distances
        @native.attenuation_distances
      end

      # Sets how fast the Source's volume falls with distance, matching
      # Source:setRolloff (src/modules/audio/wrap_Source.cpp,
      # w_Source_setRolloff): 1 as the distance model has it, more to fall
      # faster, 0 not to fall.
      #
      # Raises RuntimeError with LÖVE's message for a negative rolloff, and
      # for a stereo Source.
      #
      # === Example
      #
      #   campfire.rolloff = 2
      def rolloff=(rolloff)
        @native.set_rolloff(rolloff)
      end

      # The Float rolloff, matching Source:getRolloff
      # (src/modules/audio/wrap_Source.cpp, w_Source_getRolloff).
      #
      # === Example
      #
      #   campfire.rolloff # => 1.0
      def rolloff
        @native.rolloff
      end

      # Sets how much the air muffles the Source with distance, matching
      # Source:setAirAbsorption (src/modules/audio/wrap_Source.cpp,
      # w_Source_setAirAbsorption): 0, none, by default, up to 10.
      #
      # Raises RuntimeError with LÖVE's message for a negative factor, and
      # for a stereo Source.
      #
      # === Example
      #
      #   thunder.air_absorption = 1
      def air_absorption=(factor)
        @native.set_air_absorption(factor)
      end

      # The Float air absorption factor, matching Source:getAirAbsorption
      # (src/modules/audio/wrap_Source.cpp, w_Source_getAirAbsorption).
      #
      # === Example
      #
      #   thunder.air_absorption # => 0.0
      def air_absorption
        @native.air_absorption
      end

      # Moves the Source's playback to +offset+, matching Source:seek
      # (src/modules/audio/wrap_Source.cpp, w_Source_seek).
      #
      # [offset] Float or Integer position to play from.
      # [unit] <tt>:seconds</tt>, by default, or <tt>:samples</tt>.
      #
      # Returns +nil+. Raises ArgumentError for a negative offset or a unit
      # LÖVE does not know.
      #
      # === Example
      #
      #   music.seek(30)
      def seek(offset, unit = nil)
        @native.seek(offset, unit && EnumName.of(unit))
      end

      # Where the Source plays, as a Float, in <tt>:seconds</tt>, by
      # default, or <tt>:samples</tt>, matching Source:tell
      # (src/modules/audio/wrap_Source.cpp, w_Source_tell).
      #
      # Raises ArgumentError for a unit LÖVE does not know.
      #
      # === Example
      #
      #   music.tell # => 30.0
      def tell(unit = nil)
        @native.tell(unit && EnumName.of(unit))
      end

      # How long the Source's sound is, as a Float, in <tt>:seconds</tt>,
      # by default, or <tt>:samples</tt>, matching Source:getDuration
      # (src/modules/audio/wrap_Source.cpp, w_Source_getDuration); -1 where
      # the decoder cannot tell.
      #
      # Raises ArgumentError for a unit LÖVE does not know.
      #
      # === Example
      #
      #   music.duration(:samples) # => 1323000.0
      def duration(unit = nil)
        @native.duration(unit && EnumName.of(unit))
      end

      # How many of a streaming or queueable Source's buffers are free, as
      # an Integer, matching Source:getFreeBufferCount
      # (src/modules/audio/wrap_Source.cpp, w_Source_getFreeBufferCount);
      # 0 for a static Source.
      #
      # === Example
      #
      #   music.free_buffer_count # => 0
      def free_buffer_count
        @native.free_buffer_count
      end

      # Queues samples to play after those already queued, from a SoundData
      # or from raw memory, matching Source:queue (src/modules/audio/wrap_Source.cpp,
      # w_Source_queue), and returns whether it could, as when the Source
      # has a free buffer.
      #
      # [samples] Lota::Sound::SoundData whose sample rate, bit depth, and
      #   channels match the Source's, or a Fiddle::Pointer to samples.
      # [offset] Integer byte to start from, given with +length+; 0 when
      #   left out.
      # [length] Integer bytes to queue; all of a SoundData's when left
      #   out.
      #
      # So <tt>queue(sounddata, length)</tt> queues the first +length+
      # bytes, and <tt>queue(sounddata, offset, length)</tt> those from
      # +offset+, as LÖVE counts its arguments.
      #
      # A pointer says nothing about the samples behind it, so
      # <tt>queue(pointer, offset, length, samplerate, bitdepth,
      # channels)</tt> takes all six. The samples are copied before it
      # returns. Lota, like LÖVE, can't check that the memory holds +length+
      # bytes from +offset+: a wrong length reads past it, and can crash the
      # game.
      #
      # Raises TypeError for +samples+ of any other kind, and for a number
      # that is missing or is not one, +nil+ too. Raises RuntimeError
      # (<tt>"Data region out of bounds."</tt>) for bytes a SoundData does
      # not hold and for a negative +offset+ or +length+, and with LÖVE's
      # message for a Source that is not <tt>:queue</tt> or for samples that
      # do not match it.
      #
      # === Examples
      #
      #   samples = Lota::Sound::SoundData.new(1024, 44_100, 16, 1)
      #   synth.queue(samples) # => true
      #   synth.queue(samples.ffi_pointer, 0, samples.size, 44_100, 16, 1) # => true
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
      # +pointer+. :nodoc:
      private def queue_pointer(pointer, region)
        ArgumentCount.check(region.size + 1, 6)
        offset, length, samplerate, bitdepth, channels = region
        @native.queue_pointer(pointer.to_i, Lua.check_integer(offset), Lua.check_integer(length),
          Lua.check_integer(samplerate), Lua.check_integer(bitdepth), Lua.check_integer(channels))
      end

      # Filters the Source's sound, matching Source:setFilter
      # (src/modules/audio/wrap_Source.cpp, w_Source_setFilter), and
      # returns whether it could (rule 7 of
      # doc/contributors/design/translation.md), as with no effects on the
      # system.
      #
      # [settings] LÖVE's table of the filter's settings, as keywords (rule
      #   10): +type+, <tt>:lowpass</tt>, <tt>:highpass</tt>, or
      #   <tt>:bandpass</tt>, and +volume+, +lowgain+, and +highgain+, each a
      #   number from 0 to 1, as the type has them. With no settings, it
      #   removes the filter.
      #
      # Raises RuntimeError with LÖVE's message for settings without a
      # +type+, a setting the type does not have, or a setting that is not
      # a number, and ArgumentError for a type LÖVE does not know.
      #
      # === Examples
      #
      #   source.set_filter(type: :lowpass, volume: 0.5, highgain: 0.3) # => true
      #   source.set_filter # => true
      def set_filter(*no_settings, **settings)
        ArgumentCount.none_after(0, no_settings.all?(&:nil?) && (no_settings.empty? || settings.empty?))
        @native.set_filter(Audio.__send__(:setting_pairs, settings))
      end

      # The Source's filter, matching Source:getFilter
      # (src/modules/audio/wrap_Source.cpp, w_Source_getFilter), as a
      # frozen Lota::Audio::Filter, or +nil+ when it has none. LÖVE also
      # fills in a table the caller passes; a Filter is frozen, so Lota
      # makes a new one each time and takes no table (rule 29).
      #
      # === Example
      #
      #   source.filter.type # => :lowpass
      def filter
        pairs = @native.filter
        pairs && Filter.__send__(:of, pairs)
      end

      # Sends the Source's sound through the effect +name+, which
      # Lota::Audio.set_effect made, matching Source:setEffect
      # (src/modules/audio/wrap_Source.cpp, w_Source_setEffect), and
      # returns whether it could (rule 7).
      #
      # The forms:
      #
      # [<tt>set_effect(name)</tt>, <tt>set_effect(name, true)</tt>]
      #   through the effect, unfiltered.
      # [<tt>set_effect(name, false)</tt>] no longer through it.
      # [<tt>set_effect(name, **filter)</tt>] through it, filtered by the
      #   settings #set_filter takes.
      #
      # Raises TypeError for an +enabled+ that is not +true+, +false+, or
      # +nil+, as LÖVE raises for anything there but a boolean or a table,
      # and ArgumentError for a filter after a boolean, which LÖVE ignores.
      #
      # === Examples
      #
      #   source.set_effect("echo") # => true
      #   source.set_effect("echo", type: :highpass, volume: 0.3, lowgain: 0.1)
      #   source.set_effect("echo", false)
      def set_effect(name, enabled = nil, **filter)
        unless enabled.nil? || enabled == true || enabled == false
          raise TypeError, "wrong argument type #{enabled.class} (expected true or false)"
        end

        ArgumentCount.none_after(2, enabled.nil? || filter.empty?)
        @native.set_effect(name, enabled != false, Audio.__send__(:setting_pairs, filter))
      end

      # Whether the Source plays through the effect +name+, and the filter
      # it plays through it with, matching Source:getEffect
      # (src/modules/audio/wrap_Source.cpp, w_Source_getEffect), as an
      # Array (rule 4): <tt>[false]</tt>, <tt>[true]</tt>, or +true+ and a
      # frozen Lota::Audio::Filter. LÖVE also fills in a table the caller
      # passes; Lota takes none (rule 29).
      #
      # === Example
      #
      #   source.effect("echo") # => [true]
      def effect(name)
        set, pairs = @native.effect(name)
        pairs.is_a?(Array) ? [set == true, Filter.__send__(:of, pairs)] : [set == true]
      end

      # The names of the effects the Source plays through, as an Array,
      # matching Source:getActiveEffects
      # (src/modules/audio/wrap_Source.cpp, w_Source_getActiveEffects).
      #
      # === Example
      #
      #   source.active_effects # => ["echo"]
      def active_effects
        @native.active_effects
      end

      # The numbers of a writer of several values (rule 6 of
      # doc/contributors/design/translation.md), one value or an Array, of which
      # it reads +expected+. :nodoc:
      private_class_method def self.numbers(value, expected)
        ArgumentCount.written(value, expected)
      end

      # One of those numbers, as luaL_checknumber reads it, or as
      # luaL_optnumber reads it with +default+ when it is nil. :nodoc:
      private_class_method def self.number(value, default = nil)
        value = default if value.nil?
        Lua.check_number(value)
      end

      # How the Source holds its sound, as a Symbol, matching
      # Source:getType (src/modules/audio/wrap_Source.cpp,
      # w_Source_getType): <tt>:static</tt>, <tt>:stream</tt>, or
      # <tt>:queue</tt> (rules 9 and 34 of
      # doc/contributors/design/translation.md).
      #
      # A Source has no +type+, as LÖVE's Source answers both Object:type
      # and getType; #object_type is LÖVE's name for its class.
      #
      # === Example
      #
      #   Lota::Audio::Source.new("click.ogg", :static).get_type # => :static
      def get_type
        @native.get_type.to_sym
      end
    end
  end
end
