# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

# What a gamepad and a microphone answer, whatever is plugged into the
# computer that runs the tests: each object here wraps a stand-in for the
# engine's, which gives fixed answers and keeps what it was asked.
class DeviceAnswersTest < Minitest::Test
  # Answers each method that +answers+ has, and keeps each call in +calls+.
  class Engine
    attr_reader :calls

    def initialize(answers)
      @calls = []
      answers.each do |name, answer|
        define_singleton_method(name) do |*arguments|
          @calls << [name, *arguments]
          answer
        end
      end
    end
  end

  def wrap(wrapper, **answers)
    engine = Engine.new(answers)
    [wrapper.__send__(:from_native, engine), engine]
  end

  def joystick(**) = wrap(Lota::Joystick::Joystick, **)

  def microphone(**) = wrap(Lota::Audio::RecordingDevice, **)

  def test_a_joystick_says_which_device_it_is
    pad, = joystick(id: [1, 7], device_info: [0x054C, 0x0CE6, 0x0100], device_connection_state: "wireless", gamepad_type: "ps5")

    assert_equal [1, 7], pad.id
    assert_equal [0x054C, 0x0CE6, 0x0100], pad.device_info
    assert_equal :wireless, pad.device_connection_state
    assert_equal :ps5, pad.gamepad_type
  end

  def test_a_joysticks_power_has_a_percent_only_where_the_engine_knows_it
    { ["onbattery", 80] => [:onbattery, 80], ["unknown", nil] => [:unknown, nil] }.each do |answer, power|
      assert_equal power, joystick(device_power_info: answer).first.device_power_info
    end
  end

  def test_a_gamepads_binding_is_a_button_a_hats_direction_or_nothing
    { ["button", 1] => [:button, 1], ["hat", 1, "u"] => [:hat, 1, :u], [] => [] }.each do |answer, binding|
      assert_equal binding, joystick(gamepad_mapping: answer).first.gamepad_mapping(:a)
    end
  end

  def test_a_gamepads_sensor_turns_on_and_reads
    pad, engine = joystick(set_sensor_enabled: nil, sensor_enabled?: true, sensor_data: [0.0, 9.8, 0.0])
    pad.sensor_enabled = :accelerometer, true

    assert pad.sensor_enabled?(:accelerometer)
    assert_equal [0.0, 9.8, 0.0], pad.sensor_data(:accelerometer)
    assert_equal [[:set_sensor_enabled, "accelerometer", true], [:sensor_enabled?, "accelerometer"], [:sensor_data, "accelerometer"]],
      engine.calls
  end

  def test_a_microphone_says_how_it_records
    mic, = microphone(sample_count: 512, sample_rate: 44_100, bit_depth: 16, channel_count: 1, name: "Built-in", recording?: true)

    assert_equal [512, 44_100, 16, 1, "Built-in"], [mic.sample_count, mic.sample_rate, mic.bit_depth, mic.channel_count, mic.name]
    assert_predicate mic, :recording?
  end

  def test_a_microphone_starts_with_its_settings_or_the_engines
    mic, engine = microphone(start: true)

    assert mic.start
    assert mic.start(32_000, 44_100)
    assert_equal [[:start, nil, nil, nil, nil], [:start, 32_000, 44_100, nil, nil]], engine.calls
    assert_raises(TypeError) { mic.start(nil, 44_100) }
  end

  def test_a_microphone_that_heard_nothing_has_no_sound
    mic, = microphone(data: nil, stop: nil)

    assert_nil mic.data
    assert_nil mic.stop
  end
end
