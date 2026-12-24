# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../lovetest/lovetest_helper"
require_relative "../replaced_method"

# The forms of love.audio.newSource (src/modules/audio/wrap_Audio.cpp:
# 47-102), Source's positional methods and seek (wrap_Source.cpp), and the
# listener's, beyond what Lövetest's tests for them check
# (test/lovetest/tests/audio.rb): sources from memory, LÖVE's type rules,
# and the errors LÖVE raises.
class AudioSourceTest < Minitest::Test
  include ReplacedMethod

  Source = Lota::Audio::Source

  def setup
    EngineHelper.open_window
  end

  def click_data
    Lota::Filesystem.new_file_data(File.binread(File.join(Lovetest::RESOURCES, "clickmono.ogg")), "clickmono.ogg").first
  end

  def test_a_sound_data_plays_as_a_static_source_with_its_samples
    data = Lota::Sound::SoundData.new(4410, 44_100, 16, 1)
    source = Source.new(data)

    assert_equal [:static, 1, 4410.0], [source.get_type, source.channel_count, source.duration(:samples)]
  end

  # w_RecordingDevice_start (wrap_RecordingDevice.cpp:44-50) reads
  # samples with luaL_checkinteger once it is given any argument, so an
  # explicit nil raises where no arguments at all record as before. The
  # device here has no engine object behind it, since most runs can't record:
  # start must refuse before it asks the engine for anything.
  def test_recording_needs_its_samples_once_any_setting_is_given
    device = Lota::Audio::RecordingDevice.__send__(:from_native, nil)

    error = assert_raises(TypeError) { device.start(nil, 44_100) }
    assert_equal "bad argument to 'Lota::Audio::RecordingDevice#start' (number expected, got nil)", error.message
    assert_raises(TypeError) { device.start(nil) }
    assert_raises(TypeError) { device.start("all", 44_100) }
  end

  def test_a_decoder_streams_whatever_type_is_given
    decoder = Lota::Sound::Decoder.new("resources/clickmono.ogg")

    assert_equal :stream, Source.new(decoder).get_type
    assert_equal :stream, Source.new(Lota::Sound::Decoder.new("resources/clickmono.ogg"), :static).get_type
  end

  def test_file_data_makes_a_source_of_either_type
    static = Source.new(click_data, :static)
    stream = Source.new(click_data, :stream)

    assert_equal [:static, 2927.0], [static.get_type, static.duration(:samples)]
    assert_equal [:stream, 1], [stream.get_type, stream.channel_count]
  end

  # SPDX-SnippetBegin
  # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
  # SPDX-License-Identifier: Zlib

  # w_newSource makes a Decoder of anything luax_cangetdata takes, a File
  # and any Data among them (src/modules/audio/wrap_Audio.cpp:63-79).
  def test_a_file_or_any_data_makes_a_source_of_either_type
    file, = Lota::Filesystem.open_file("resources/clickmono.ogg", :c)
    bytes = Lota::Data::ByteData.new(click_data.string)

    assert_equal [:static, 2927.0], [Source.new(file, :static).get_type, Source.new(bytes, :static).duration(:samples)]
    assert_equal :stream, Source.new(bytes, :stream).get_type
  end

  # SPDX-SnippetEnd

  def test_a_stream_reads_its_file_as_its_stream_type_says
    assert_equal :stream, Source.new("resources/clickmono.ogg", :stream, :memory).get_type
    assert_raises(ArgumentError) { Source.new("resources/clickmono.ogg", :stream, :tape) }
  end

  def test_a_file_needs_a_type_that_love_knows
    assert_raises(TypeError) { Source.new("resources/clickmono.ogg") }
    unknown = assert_raises(ArgumentError) { Source.new("resources/clickmono.ogg", :loud) }
    queue = assert_raises(RuntimeError) { Source.new("resources/clickmono.ogg", :queue) }

    assert_equal "Invalid source type 'loud', expected one of: 'static', 'stream', 'queue'", unknown.message
    assert_match(/\ACannot create queueable sources using Lota::Audio::Source\.new/, queue.message)
  end

  def test_anything_else_is_not_a_source
    error = assert_raises(TypeError) { Source.new(true, :static) }

    assert_equal "wrong argument type TrueClass (expected Lota::Sound::Decoder or Lota::Sound::SoundData)", error.message
  end

  # A looping Source stays playing for as long as a test looks at it.
  def looping_sources(count)
    Array.new(count) do
      Source.new(Lota::Sound::SoundData.new(44_100, 44_100, 16, 1), :static).tap { |source| source.looping = true }
    end
  end

  # w_play, w_stop, and w_pause take one Source, several, or a table of them
  # (wrap_Audio.cpp:119-208).
  def test_several_sources_play_stop_and_pause_together
    first, second = looping_sources(2)

    assert Lota::Audio.play(first, second)
    assert_predicate first, :playing?
    assert_predicate second, :playing?
    assert_nil Lota::Audio.pause(first, second)
    refute_predicate first, :playing?
    refute_predicate second, :playing?
    assert Lota::Audio.play(first, second)
    assert_nil Lota::Audio.stop(first, second)
    refute_predicate first, :playing?
    refute_predicate second, :playing?
  end

  def test_an_array_of_sources_plays_stops_and_pauses_as_a_table_does
    first, second = looping_sources(2)

    assert Lota::Audio.play([first, second])
    assert_predicate second, :playing?
    assert_nil Lota::Audio.pause([first, second])
    refute_predicate first, :playing?
    assert Lota::Audio.play([first, second])
    assert_nil Lota::Audio.stop([first, second])
    refute_predicate second, :playing?
  end

  def test_a_list_of_sources_holds_only_sources
    first, = looping_sources(1)

    assert_equal "wrong argument type Symbol (expected Lota::Audio::Source)",
      assert_raises(TypeError) { Lota::Audio.play(first, :second) }.message
    assert_raises(TypeError) { Lota::Audio.play([first, :second]) }
    assert_raises(TypeError) { Lota::Audio.stop(first, 1) }
    assert_raises(TypeError) { Lota::Audio.pause([first, nil]) }
    assert_raises(TypeError) { Lota::Audio.play(:first) }
  end

  def test_seek_and_tell_in_samples
    source = Source.new("resources/clickmono.ogg", :static)
    source.seek(441, :samples)

    assert_equal 441.0, source.tell(:samples)
    assert_in_delta 0.01, source.tell, 1e-6
  end

  def test_seek_refuses_a_negative_position_and_unknown_units
    source = Source.new("resources/clickmono.ogg", :static)
    negative = assert_raises(ArgumentError) { source.seek(-1) }

    assert_equal "can't seek to a negative position", negative.message
    assert_raises(ArgumentError) { source.seek(1, :beats) }
    assert_raises(ArgumentError) { source.tell(:beats) }
    assert_raises(ArgumentError) { source.duration(:beats) }
  end

  # LÖVE places only a mono Source in space (audio/openal/Source.cpp).
  def test_a_stereo_source_has_no_place_in_space
    stereo = Source.new("resources/click.ogg", :static)

    assert_raises(RuntimeError) { stereo.position = 1, 2, 3 }
    assert_raises(RuntimeError) { stereo.relative = true }
  end

  # w_Source_setRelative reads its flag with luax_checkboolean
  # (wrap_Source.cpp:236-241, src/common/runtime.cpp:259-263), which
  # raises for anything but true or false, nil included.
  def test_relative_takes_only_true_or_false
    mono = Source.new("resources/clickmono.ogg", :static)
    mono.relative = true

    [nil, 0, "no"].each do |enable|
      error = assert_raises(TypeError) { mono.relative = enable }

      assert_equal "wrong argument type #{enable.class} (expected true or false)", error.message
    end
    assert_predicate mono, :relative?
  end

  def test_a_position_left_without_z_is_at_zero
    mono = Source.new("resources/clickmono.ogg", :static)
    mono.position = 4, 5
    Lota::Audio.position = 1, 2

    assert_equal [4.0, 5.0, 0.0], mono.position
    assert_equal [1.0, 2.0, 0.0], Lota::Audio.position
    assert_raises(TypeError) { mono.position = 4 }
  end

  def test_attenuation_distances_and_rolloff_refuse_negatives
    mono = Source.new("resources/clickmono.ogg", :static)
    mono.attenuation_distances = 10, 100

    assert_equal [10.0, 100.0], mono.attenuation_distances
    assert_raises(RuntimeError) { mono.attenuation_distances = -1, 100 }
    assert_raises(RuntimeError) { mono.rolloff = -1 }
    assert_raises(RuntimeError) { mono.volume_limits = 2, 3 }
  end

  def test_an_unknown_distance_model_raises_loves_error
    error = assert_raises(ArgumentError) { Lota::Audio.distance_model = :far }

    assert_match(/\AInvalid distance model 'far', expected one of: /, error.message)
  ensure
    Lota::Audio.distance_model = :inverseclamped
  end

  # w_Source_setEffect (wrap_Source.cpp:470-492) takes a boolean at
  # argument 3 as on or off, and anything else but nil only as a filter's
  # table, which setFilterReadFilter checks with luaL_checktype
  # (lines 356-361); Lota's table is keywords (rule 10).
  def test_set_effect_takes_true_false_or_a_filters_keywords
    mono = Source.new("resources/clickmono.ogg", :static)

    [5, "on", { type: :lowpass }].each do |enabled|
      error = assert_raises(TypeError) { mono.set_effect("echo", enabled) }
      assert_equal "wrong argument type #{enabled.class} (expected true or false)", error.message
    end
    assert_empty mono.active_effects
  end

  # w_Source_queue's other form (wrap_Source.cpp:571-586) takes a light
  # userdata, which is a Fiddle::Pointer in Ruby, and all five numbers.
  def test_queue_takes_a_pointer_to_samples
    synth = Lota::Audio::QueueableSource.new(44_100, 16, 1, 3)
    data = Lota::Sound::SoundData.new(64, 44_100, 16, 1)
    pointer = data.ffi_pointer

    assert synth.queue(pointer, 0, 128, 44_100, 16, 1)
    assert synth.queue(pointer, 64, "64", 44_100.0, 16, 1)
    assert_equal 1, synth.free_buffer_count
    assert_equal "Data region out of bounds.", assert_raises(RuntimeError) { synth.queue(pointer, -1, 64, 44_100, 16, 1) }.message
    assert_equal "Data region out of bounds.", assert_raises(RuntimeError) { synth.queue(pointer, 0, -1, 44_100, 16, 1) }.message
    assert_raises(RuntimeError) { synth.queue(pointer, 0, 64, 22_050, 16, 1) }
    error = assert_raises(TypeError) { synth.queue(pointer, 0, 64, 44_100, 16) }
    assert_equal "bad argument to 'Lota::Audio::Source#queue' (number expected, got nil)", error.message
    error = assert_raises(TypeError) { synth.queue(pointer.to_i, 0, 64, 44_100, 16, 1) }
    assert_equal "wrong argument type Integer (expected Lota::Sound::SoundData or Fiddle::Pointer)", error.message
  end

  # w_Source_queue (wrap_Source.cpp:540-585) reads the length, or the
  # offset and length, with luaL_checknumber when given them, so nil
  # raises, and refuses anything but a SoundData with luax_typerror.
  def test_queue_takes_a_sound_data_and_numbers_for_its_region
    synth = Lota::Audio::QueueableSource.new(44_100, 16, 1)
    data = Lota::Sound::SoundData.new(1024, 44_100, 16, 1)

    error = assert_raises(TypeError) { synth.queue("samples") }
    assert_equal "wrong argument type String (expected Lota::Sound::SoundData or Fiddle::Pointer)", error.message
    error = assert_raises(TypeError) { synth.queue(data, nil) }
    assert_equal "bad argument to 'Lota::Audio::Source#queue' (number expected, got nil)", error.message
    assert_raises(TypeError) { synth.queue(data, 0, nil) }
    assert_raises(TypeError) { synth.queue(data, "start", 16) }
    assert synth.queue(data, 16)
  end

  def test_orientation_needs_six_numbers
    assert_raises(TypeError) { Lota::Audio.orientation = 1, 2, 3 }
  end

  def test_an_effect_is_settings_or_false
    error = assert_raises(TypeError) { Lota::Audio.set_effect("cave", true) }

    assert_equal "wrong argument type TrueClass (expected false)", error.message
  end

  # Which filters there are, and whether one is on, is the system's to say.
  def test_the_spatialization_is_whether_it_is_on_and_a_filter_the_system_has
    on, = Lota::Audio.output_spatialization

    assert_includes [true, false], on
    assert(Lota::Audio.output_spatialization_filters.all?(String))
  end

  def test_a_queueable_source_is_a_source_of_type_queue
    assert_operator Lota::Audio::QueueableSource, :===, Lota::Audio::QueueableSource.new(44_100, 16, 1, 4)
    refute_operator Lota::Audio::QueueableSource, :===, Lota::Audio::Source.new("resources/clickmono.ogg", :static)
    refute_operator Lota::Audio::QueueableSource, :===, :queue
  end

  # Whether a system has effects is OpenAL Soft's to say, so a stand-in for
  # the engine's Source has one here.
  def test_a_sources_effect_has_its_filter
    source = Lota::Audio::Source.new("resources/clickmono.ogg", :static)
    replacing(source.__send__(:native), :effect, -> (_name) { [true, [["type", "lowpass"], ["volume", 0.5]]] }) do
      set, filter = source.effect("cave")

      assert set
      assert_equal [:lowpass, 0.5], [filter.type, filter.volume]
    end
  end
end
