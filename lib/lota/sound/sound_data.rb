# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Sound
    # Every sample of a sound, decoded, matching LÖVE's SoundData class
    # (src/modules/sound/SoundData.h).
    #
    # A SoundData holds a sound as a run of sample frames, one sample for
    # each channel in each, at its sample rate: a sound decoded from a
    # file, or silence the game writes into, sample by sample, to make a
    # sound of its own. Each sample reads and writes as a Float from -1 to
    # 1, however many bits it is stored in.
    #
    # LÖVE's SoundData is a Data, so it inherits Data's methods from
    # Lota::Data: its #size, its bytes as a #string, and more.
    #
    # === Example
    #
    #   beep = Lota::Sound::SoundData.new(44_100 / 10, 44_100, 16, 1)
    #   beep.sample_count.times do |i|
    #     beep.sample = i, Math.sin(i * 2 * Math::PI * 440 / 44_100) * 0.5
    #   end
    class SoundData < Data
      # Wraps a SoundData the engine made. :nodoc:
      private_class_method def self.from_native(native)
        sound_data = allocate
        sound_data.instance_variable_set(:@native, native)
        sound_data.freeze
      end

      # Makes a SoundData, matching love.sound.newSoundData
      # (src/modules/sound/wrap_Sound.cpp, w_newSoundData), in one of two
      # forms:
      #
      # - <tt>SoundData.new(samples, sample_rate = 44100, bit_depth = 16,
      #   channels = 2)</tt>: silence of +samples+ sample frames, as an
      #   Integer, at +sample_rate+ frames a second, with +bit_depth+ bits,
      #   8 or 16, in each sample, and +channels+ channels.
      # - <tt>SoundData.new(file, buffer_size = 16384, type = nil)</tt>:
      #   every sample of a sound file, as a String path in the game's
      #   folder or its save directory or a Lota::Filesystem::FileData,
      #   decoded by the Lota::Sound::Decoder that
      #   <tt>Decoder.new(file, buffer_size, type)</tt> makes, as LÖVE hands
      #   its arguments to newDecoder; or a Lota::Sound::Decoder, which
      #   decodes all it has left, given alone.
      #
      # An argument left out or +nil+ takes its default, as LÖVE reads it.
      #
      # Raises RuntimeError, with LÖVE's message, for a sample count,
      # sample rate, or channel count below 1 or a bit depth but 8 or 16,
      # for a file the engine cannot open or decode, and when the sound
      # module is not open; and ArgumentError for more than its form takes,
      # and, with LÖVE's message, for a stream type LÖVE does not know.
      #
      # === Examples
      #
      #   Lota::Sound::SoundData.new("sounds/click.wav")
      #   Lota::Sound::SoundData.new("sounds/click.wav", 4096, :memory)
      #   Lota::Sound::SoundData.new(1378, 44_100, 16, 1)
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

      # Makes this SoundData, a copy of +source+ by Ruby's +clone+ or
      # +dup+, LÖVE's copy, matching SoundData:clone
      # (src/modules/sound/wrap_SoundData.cpp, w_SoundData_clone): a new
      # SoundData with a copy of every sample, so a change to one leaves
      # the other as it was (doc/contributors/design/translation.md).
      #
      # === Example
      #
      #   copy = sound.clone
      #   copy.sample = 0, 1
      #   sound.sample(0) # => -0.00021362956633198035
      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end

      # How many channels the sound has, as an Integer: 1 for mono, 2 for
      # stereo, matching SoundData:getChannelCount as LÖVE runs it, in the
      # LuaJIT code that takes over from its C++
      # (src/modules/sound/wrap_SoundData.lua).
      #
      # === Example
      #
      #   sound.channel_count # => 2
      def channel_count
        @native.channel_count
      end

      # How many bits each sample has, as an Integer, 8 or 16, matching
      # SoundData:getBitDepth as LÖVE runs it, in its LuaJIT code
      # (src/modules/sound/wrap_SoundData.lua).
      #
      # === Example
      #
      #   sound.bit_depth # => 16
      def bit_depth
        @native.bit_depth
      end

      # How many sample frames the sound plays a second, as an Integer,
      # matching SoundData:getSampleRate as LÖVE runs it, in its LuaJIT
      # code (src/modules/sound/wrap_SoundData.lua).
      #
      # === Example
      #
      #   sound.sample_rate # => 44100
      def sample_rate
        @native.sample_rate
      end

      # How many sample frames the sound has, one sample for each channel
      # in each, as an Integer, matching SoundData:getSampleCount as LÖVE
      # runs it, in its LuaJIT code (src/modules/sound/wrap_SoundData.lua).
      #
      # === Example
      #
      #   sound.sample_count # => 2927
      def sample_count
        @native.sample_count
      end

      # How many seconds the sound lasts, as a Float, matching
      # SoundData:getDuration as LÖVE runs it, in its LuaJIT code
      # (src/modules/sound/wrap_SoundData.lua).
      #
      # === Example
      #
      #   sound.duration # => 0.06637188047170639
      def duration
        @native.duration
      end

      # Sample +i+ of the sound, from -1 to 1, as a Float, matching
      # SoundData:getSample as LÖVE runs it, in the LuaJIT code that takes
      # over from its C++ (src/modules/sound/wrap_SoundData.lua).
      #
      # [i] Float or Integer position of the sample, rounded down: of the
      #   sample frame when +channel+ is given, and among every channel's
      #   samples, frame after frame, when it is not.
      # [channel] Integer channel, counting from 1, or +nil+.
      #
      # Raises RuntimeError, with LÖVE's message, for a channel the sound
      # does not have, and for a sample outside it.
      #
      # === Examples
      #
      #   sound.sample(0)    # => -0.00021362956633198035
      #   sound.sample(0, 2) # => 0.00027466658528397473
      def sample(i, channel = nil)
        @native.sample(i, channel)
      end

      # Sets a sample of the sound, matching SoundData:setSample as LÖVE
      # runs it, in the LuaJIT code that takes over from its C++
      # (src/modules/sound/wrap_SoundData.lua), whose several values rule 6 of
      # doc/contributors/design/translation.md makes one Array.
      #
      # [arguments] An Array of the sample's position and its Float or
      #   Integer value, from -1 to 1, or of its position, its Integer
      #   channel, counting from 1, and its value. The position is rounded
      #   down, as #sample rounds it.
      #
      # Raises RuntimeError, with LÖVE's message, for a channel the sound
      # does not have, and for a sample outside it.
      #
      # === Examples
      #
      #   sound.sample = 0, 0.5
      #   sound.sample = 0, 2, -0.5
      #
      # A +nil+ after a position and a value changes nothing, as in LÖVE.
      def sample=(arguments)
        unless arguments.size.between?(2, 3)
          raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 2..3)"
        end

        # SoundData:setSample takes a nil sample to mean that the value
        # before it is the sample (wrap_SoundData.lua:99-105).
        arguments = arguments.first(2) if arguments.size == 3 && arguments.last.nil?
        @native.set_sample(arguments)
      end

      # Copies +count+ sample frames of +source+, from frame +source_start+,
      # into this SoundData from frame +destination_start+, matching
      # SoundData:copyFrom (src/modules/sound/wrap_SoundData.cpp,
      # w_SoundData_copyFrom).
      #
      # [source] Lota::Sound::SoundData with as many channels.
      # [source_start] Integer first frame of +source+ to copy.
      # [count] Integer how many frames.
      # [destination_start] Integer frame they go to.
      #
      # Samples of another bit depth are converted. Raises RuntimeError,
      # with LÖVE's message, for a +source+ with another number of
      # channels, and for frames outside either SoundData.
      #
      # === Example
      #
      #   loud.copy_from(quiet, 0, 100)
      def copy_from(source, source_start, count, destination_start = 0)
        @native.copy_from(source.native, source_start, count, destination_start)
      end

      # A new SoundData of +length+ sample frames of this one, from frame
      # +start+, matching SoundData:slice
      # (src/modules/sound/wrap_SoundData.cpp, w_SoundData_slice).
      #
      # [start] Integer first frame.
      # [length] Integer how many frames; -1, or left out, for every frame
      #   from +start+ on.
      #
      # Raises RuntimeError, with LÖVE's message, for a +length+ of 0 and
      # for frames outside this SoundData.
      #
      # === Example
      #
      #   sound.slice(0, 100).sample_count # => 100
      def slice(start, length = -1)
        SoundData.__send__(:from_native, @native.slice(start, length))
      end
    end
  end
end
