# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "../test/test_audio"
require_relative "../test/test_home"
require_relative "test_files"

# Lövetest, LÖVE's own test suite (vendor/love/testing), run by the
# reference love (tasks/reference_love.rb), so that what it does on a
# computer can be set beside what its translation does in Lota: a test that
# fails here too isn't Lota's.
class ReferenceLovetest
  # Raised when a test failed, or LÖVE wrote no report.
  class Failure < StandardError; end

  # Lövetest's report of the run it makes with no arguments, and the line
  # in it that counts its failures
  # (testing/classes/TestSuite.lua, printResult).
  REPORT = "output/lovetest_all.md"
  FAILED = /^<!-- PASSED \d+ \|\| FAILED (\d+) /

  # [love] The reference love's executable.
  # [testing] Lövetest's folder.
  # [root] Where the run goes: a copy of +testing+, since Lövetest writes
  #        into its own folder, and the run's home.
  # [out] Where the report is printed.
  # [platform] The RUBY_PLATFORM of the run.
  def initialize(love:, testing:, root:, out: $stdout, platform: RUBY_PLATFORM)
    @love = love
    @testing = testing
    @copy = File.join(root, "testing")
    @home = File.join(root, "home")
    @root = root
    @out = out
    @platform = platform
  end

  # Runs every test, prints Lövetest's report, and raises Failure unless
  # none failed. LÖVE exits with 0 whatever failed, so the report decides.
  def run
    copy
    system(environment, @love, @copy)
    report = File.join(@copy, REPORT)
    raise Failure, "Lövetest wrote no report at #{report}" unless File.file?(report)

    text = File.read(report)
    @out.puts text
    failed = text[FAILED, 1]
    raise Failure, "#{failed || 'an unknown number'} of Lövetest's tests failed: #{report}" unless failed == "0"
  end

  private def copy
    FileUtils.rm_rf(@root)
    FileUtils.mkdir_p(@home)
    FileUtils.cp_r(@testing, @copy)
    FileUtils.rm_f(File.join(@copy, REPORT))
  end

  # What Lota's tests run under (test/test_helper.rb): no sound and no
  # microphone, windows that stay in the background, and nothing saved
  # outside the run's home. But where LÖVE's recording test would fail on a
  # Linux computer, for want of a device that records, it records from
  # ALSA's null device (test/alsoft_records.conf), which opens no
  # microphone either; Lota's translation of the test skips there instead.
  private def environment
    audio = @platform.include?("linux") ? TestAudio::RECORDS : TestAudio::PLAYS
    TestFiles.environment.merge("ALSOFT_CONF" => audio, "ALSOFT_DRIVERS" => nil,
      "SDL_MAC_BACKGROUND_APP" => "1", "SDL_WINDOW_ACTIVATE_WHEN_SHOWN" => "0",
      "SDL_WINDOW_ACTIVATE_WHEN_RAISED" => "0", **TestHome.environment(@home))
  end
end
