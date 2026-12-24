# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "test_audio"

# Running the tests never listens to a microphone (TestAudio).
class TestAudioTest < Minitest::Test
  RUNNER = { "GITHUB_ACTIONS" => "true" }.freeze

  def test_only_a_github_runner_on_linux_records
    assert_equal TestAudio::RECORDS, settings(RUNNER, "x86_64-linux")
    assert_equal TestAudio::RECORDS, settings(RUNNER, "aarch64-linux")
    assert_equal TestAudio::PLAYS, settings({}, "x86_64-linux")
    assert_equal TestAudio::PLAYS, settings(RUNNER, "arm64-darwin27")
    assert_equal TestAudio::PLAYS, settings(RUNNER, "x64-mingw-ucrt")
  end

  def test_the_settings_that_record_reach_only_the_null_device
    records = File.read(TestAudio::RECORDS)

    assert_match(/^drivers = wave,alsa$/, records)
    assert_match(/^\[alsa\]\ncapture = null$/, records)
  end

  def test_the_settings_that_play_cannot_record
    assert_match(/^drivers = wave$/, File.read(TestAudio::PLAYS))
  end

  def test_no_driver_named_outside_the_settings_overrides_them
    env = { "ALSOFT_DRIVERS" => "pulse" }
    TestAudio.set_up(env, platform: "x86_64-linux")

    refute env.key?("ALSOFT_DRIVERS")
  end

  private def settings(env, platform)
    env = env.dup
    TestAudio.set_up(env, platform:)
    env.fetch("ALSOFT_CONF")
  end
end
