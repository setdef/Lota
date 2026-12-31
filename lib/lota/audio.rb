# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "audio/effect"
require_relative "audio/filter"
require_relative "audio/queueable_source"
require_relative "audio/recording_device"
require_relative "audio/source"

module Lota
  module Audio
    def self.play(source, *more)
      return Native::Audio.play(native_of(source)) if more.empty? && !source.is_a?(Array)

      sources = ListArgument.values([source, *more]) #: Array[Source]
      Native::Audio.play_sources(natives_of(sources))
    end

    def self.stop(*sources)
      return Native::Audio.stop if sources.empty?

      source = sources.first
      return Native::Audio.stop_source(native_of(source)) if sources.size == 1 && !source.is_a?(Array)

      list = ListArgument.values(sources) #: Array[Source]
      Native::Audio.stop_sources(natives_of(list))
    end

    # The engine's Sources of +sources+, each checked.
    private_class_method def self.natives_of(sources)
      sources.map { |source| native_of(source) }
    end

    # The engine's Source of +source+, or TypeError, as luax_checksource
    # reads one.
    private_class_method def self.native_of(source)
      raise TypeError, "wrong argument type #{source.class} (expected Lota::Audio::Source)" unless source.is_a?(Source)

      source.__send__(:native)
    end

    def self.volume
      Native::Audio.volume
    end

    def self.volume=(volume)
      Native::Audio.set_volume(volume)
    end

    def self.active_source_count
      Native::Audio.active_source_count
    end

    def self.position=(position)
      x, y, z = Audio::Source.__send__(:numbers, position, 2..3)
      Native::Audio.set_position(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
    end

    def self.position
      Native::Audio.position
    end

    def self.orientation=(orientation)
      fx, fy, fz, ux, uy, uz = Source.__send__(:numbers, orientation, 6)
      Native::Audio.set_orientation([
        Source.__send__(:number, fx),
        Source.__send__(:number, fy),
        Source.__send__(:number, fz),
        Source.__send__(:number, ux),
        Source.__send__(:number, uy),
        Source.__send__(:number, uz),
])
    end

    def self.orientation
      Native::Audio.orientation
    end

    def self.velocity=(velocity)
      x, y, z = Audio::Source.__send__(:numbers, velocity, 2..3)
      Native::Audio.set_velocity(Source.__send__(:number, x), Source.__send__(:number, y), Source.__send__(:number, z, 0))
    end

    def self.velocity
      Native::Audio.velocity
    end

    def self.doppler_scale=(scale)
      Native::Audio.set_doppler_scale(scale)
    end

    def self.doppler_scale
      Native::Audio.doppler_scale
    end

    def self.distance_model=(model)
      Native::Audio.set_distance_model(EnumName.of(model))
    end

    def self.distance_model
      Native::Audio.distance_model.to_sym
    end

    def self.pause(*sources)
      return Native::Audio.pause.map { |native| Source.__send__(:from_native, native) } if sources.empty?

      source = sources.first
      return Native::Audio.pause_source(native_of(source)) if sources.size == 1 && !source.is_a?(Array)

      list = ListArgument.values(sources) #: Array[Source]
      Native::Audio.pause_sources(natives_of(list))
    end

    def self.set_effect(name, enabled = nil, **settings)
      raise TypeError, "wrong argument type #{enabled.class} (expected false)" unless enabled.nil? || enabled == false
      ArgumentCount.none_after(2, enabled.nil? || settings.empty?)

      Native::Audio.set_effect(name, (enabled == false) ? nil : setting_pairs(settings))
    end

    def self.effect(name)
      pairs = Native::Audio.effect(name)
      pairs && Effect.__send__(:of, pairs)
    end

    def self.active_effects
      Native::Audio.active_effects
    end

    def self.max_scene_effects
      Native::Audio.max_scene_effects
    end

    def self.max_source_effects
      Native::Audio.max_source_effects
    end

    def self.effects_supported?
      Native::Audio.effects_supported?
    end

    def self.set_mix_with_system(mix)
      Native::Audio.set_mix_with_system(mix)
    end

    def self.playback_device
      Native::Audio.playback_device
    end

    def self.playback_devices
      Native::Audio.playback_devices
    end

    def self.set_playback_device(name = nil)
      Native::Audio.set_playback_device(name) #: [true] | [false, String]
    end

    def self.recording_devices
      Native::Audio.recording_devices.map { |native| RecordingDevice.__send__(:from_native, native) }
    end

    def self.set_output_spatialization(enable, filter = nil)
      Native::Audio.set_output_spatialization(enable, filter)
    end

    def self.output_spatialization
      Native::Audio.output_spatialization #: [bool, String?]
    end

    def self.output_spatialization_filters
      Native::Audio.output_spatialization_filters
    end

    # The [name, value] pairs the engine reads an effect's or a filter's
    # keywords as, each Symbol value a name, or +nil+ for none, as LÖVE
    # reads no table.
    private_class_method def self.setting_pairs(settings)
      return nil if settings.empty?

      settings.map { |name, value| [name.name, value.is_a?(Symbol) ? value.name : value] }
    end
  end
end
