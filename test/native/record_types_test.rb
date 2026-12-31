# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../public_constants"
require_relative "public_signatures"

# The types that the signatures give the fields of each record Lota returns
# (rule 28 of doc/contributors/design/translation.md), compared with what the
# engine puts in them. Steep believes the signatures: with a wrong one, it
# finds fault with a game that uses the field right.
class RecordTypesTest < Minitest::Test
  include NativeHelper

  # Every setting of every effect, by its type (src/modules/audio/Effect.cpp,
  # basicParameters to equalizerParameters).
  EFFECTS = {
    reverb: %i[
      gain
      highgain
      density
      diffusion
      decaytime
      decayhighratio
      earlygain
      earlydelay
      lategain
      latedelay
      roomrolloff
      airabsorption
      highlimit
],
    chorus: %i[waveform phase rate depth feedback delay],
    distortion: %i[gain edge lowcut center bandwidth],
    echo: %i[delay tapdelay damping feedback spread],
    flanger: %i[waveform phase rate depth feedback delay],
    ringmodulator: %i[waveform frequency highcut],
    compressor: %i[enable],
    equalizer: %i[
      lowgain
      lowcut
      lowmidgain
      lowmidfrequency
      lowmidbandwidth
      highmidgain
      highmidfrequency
      highmidbandwidth
      highgain
      highcut
],
  }.freeze

  # A value for each setting that isn't a number.
  SETTINGS = { waveform: :sine, highlimit: true, enable: true }.freeze

  # The test that has each record, by the record's class.
  RECORDS = {
    "Lota::Audio::Effect" => :test_an_effect,
    "Lota::Audio::Filter" => :test_a_filter,
    "Lota::Filesystem::Info" => :test_a_files_info,
    "Lota::Graphics::CanvasFormats" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Graphics::GraphicsBuffer::Format" => :test_the_formats_of_a_mesh_and_a_buffer,
    "Lota::Graphics::ImageFormats" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Graphics::Mesh::VertexFormat" => :test_the_formats_of_a_mesh_and_a_buffer,
    "Lota::Graphics::Shader::BufferFormat" => :test_the_formats_of_a_shaders_buffer,
    "Lota::Graphics::Stats" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Graphics::Supported" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Graphics::SystemLimits" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Graphics::TextureFormats" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Graphics::TextureTypes" => :test_what_the_graphics_module_says_of_the_system,
    "Lota::Window::FullscreenMode" => :test_the_windows_modes,
    "Lota::Window::Mode" => :test_the_windows_modes,
  }.freeze

  def self.signatures = @signatures ||= PublicSignatures.new

  def setup
    EngineHelper.open_window
  end

  def test_every_record_has_a_test_here
    records = PublicConstants.names.select { |name| (mod = Object.const_get(name)).is_a?(Class) && mod < Lota::Record }

    assert_equal records, RECORDS.keys.sort
    assert_empty RECORDS.values - self.class.public_instance_methods
  end

  def test_an_effect
    skip "OpenAL has no effects here" unless Lota::Audio.effects_supported?

    effects = EFFECTS.map { |type, settings| effect(type, settings) }

    effects.each { |effect| assert_as_signed effect }
    assert_empty Lota::Audio::Effect.members.select { |field| effects.all? { |effect| effect[field].nil? } },
      "No effect had a value for these, so nothing checked their types"
  end

  def test_a_filter
    source = Lota::Audio::Source.new(Lota::Sound::SoundData.new(100, 8000, 16, 1))
    %i[lowpass highpass bandpass].each do |type|
      settings = { lowpass: [:highgain], highpass: [:lowgain], bandpass: %i[lowgain highgain] }.fetch(type)
      source.set_filter(type:, volume: 0.5, **settings.to_h { |name| [name, 0.5] })

      assert_as_signed source.filter
    end
  end

  def test_a_files_info
    Lota::Filesystem.write("record_types.txt", "text")

    assert_as_signed Lota::Filesystem.info("record_types.txt")
    assert_as_signed Lota::Filesystem.info("")
  ensure
    Lota::Filesystem.remove("record_types.txt")
  end

  def test_the_windows_modes
    assert_as_signed Lota::Window.mode.last
    assert_as_signed(*Lota::Window.fullscreen_modes)
  end

  def test_what_the_graphics_module_says_of_the_system
    graphics = Lota::Graphics

    assert_as_signed graphics.stats, graphics.supported, graphics.system_limits, graphics.texture_types,
      graphics.texture_formats(canvas: true), graphics.canvas_formats, graphics.image_formats
  end

  def test_the_formats_of_a_mesh_and_a_buffer
    mesh = Lota::Graphics::Mesh.new(3, :fan)
    buffer = Lota::Graphics::Buffer.new([{ name: "VertexPosition", format: :floatvec2, location: 0 }], 3, vertex: true)

    assert_as_signed(*mesh.vertex_format, *buffer.format)
  end

  def test_the_formats_of_a_shaders_buffer
    skip "compute shaders are not supported" unless Lota::Graphics.supported.glsl4

    shader = Lota::Graphics::ComputeShader.new(<<~GLSL)
      layout(std430) buffer Values { float values[]; };
      layout(local_size_x = 1) in;
      void computemain() { values[gl_GlobalInvocationID.x] = 1.0; }
    GLSL

    assert_as_signed(*shader.buffer_format("Values"))
  end

  # The effect of +type+ with every one of its +settings+ given.
  private def effect(type, settings)
    given = settings.to_h { |name| [name, SETTINGS.fetch(name, 0.5)] }
    Lota::Audio.set_effect("record types", type:, volume: 0.5, **given)
    Lota::Audio.effect("record types")
  ensure
    Lota::Audio.set_effect("record types", false)
  end

  private def assert_as_signed(*records)
    refute_empty records
    assert_empty records.flat_map { |record| self.class.signatures.wrong_fields(record) }.uniq
  end
end
