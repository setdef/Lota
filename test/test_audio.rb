# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Which of OpenAL Soft's settings a run of the tests plays and records by.
# They play into a wave file and can't record (test/alsoft.conf), so that
# running them never listens to a microphone. A GitHub runner on Linux is
# the exception: there they also record from ALSA's null device
# (test/alsoft_records.conf), so that Lövetest's recording test runs.
#
# It needs nothing loaded, as LovetestSkips, which asks it, needs nothing.
module TestAudio
  PLAYS = File.expand_path("alsoft.conf", __dir__)
  RECORDS = File.expand_path("alsoft_records.conf", __dir__)

  # Names a run's settings in +env+. ALSOFT_DRIVERS would override their
  # drivers, and so choose where the tests record from.
  def self.set_up(env = ENV, platform: RUBY_PLATFORM)
    env["ALSOFT_CONF"] = (env["GITHUB_ACTIONS"] == "true" && platform.include?("linux")) ? RECORDS : PLAYS
    env.delete("ALSOFT_DRIVERS")
  end

  # Whether +env+ names the settings that record from the null device.
  def self.records?(env) = env["ALSOFT_CONF"] == RECORDS
end
