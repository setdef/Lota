# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../engine_helper"
require_relative "../lovetest/lovetest_skips"
require_relative "rake_application"
require_relative "tree_helper"

# Runs rake test:native, the whole sanitized suite, for minutes. It has a
# file of its own, which rake coverage and rake test:at_once leave out
# (AtOnce::LEAVES_OUT), so that they run Lota's other tests of its tasks.
class SanitizedSuiteTest < Minitest::Test
  include TreeHelper
  include RakeApplication

  # What a sanitized run printed to stderr, where ASan's and UBSan's
  # reports go, and Ruby's [BUG] report when a crash reaches Ruby's
  # signal handler, less the memory map that report ends with, a
  # line for each of thousands of regions.
  def reported(err) = err.lines.grep_v(/\A\h+-\h+ [-r][-w][-x]/).join

  # A test of the native suite that skips everywhere but Linux.
  OFF_LINUX_SKIP = /^\s*skip\b.*\bunless TestHome::LINUX$/

  # How many of the native suite's tests skip off Linux, counted from
  # their source, as LovetestSkips counts Lövetest's, so that a skip added
  # off Linux is counted without a number written down for it. A skip in a
  # file's setup skips each of its tests, as refused_dialogs_test.rb's does.
  def off_linux_skips
    Dir.glob(TEST_SUITES.fetch(:native), base: ROOT).sum { |file| off_linux_skips_in(File.read(File.join(ROOT, file))) }
  end

  def off_linux_skips_in(source)
    method = nil
    source.each_line.sum do |line|
      method = Regexp.last_match(1) if line =~ /^\s*def (\w+)/
      next 0 unless line.match?(OFF_LINUX_SKIP)

      (method == "setup") ? source.scan(/^\s*def test_/).size : 1
    end
  end

  # rake test runs the sanitized suite through this test, so every line of
  # test:native runs in the gate. Its skips, counted from Lövetest's Lua
  # (test/lovetest/lovetest_skips.rb), are Lövetest's discard,
  # requestAttention, showMessageBox, openURL, vibrate, pump, and wait
  # tests, which Lövetest skips everywhere (test/lovetest/tests/graphics.rb,
  # window.rb, system.rb, and event.rb), its getSource, setSource, and
  # RecordingDevice tests, the last of which skips where OpenAL Soft plays
  # into the wave writer, as the suite's does everywhere
  # (test/lovetest/tests/filesystem.rb and audio.rb), and, on a GitHub
  # runner on Linux, the window tests xvfb cannot pass (window.rb). Off
  # Linux, each of the suite's tests that skips unless TestHome::LINUX
  # skips too, counted from the tests' source (OFF_LINUX_SKIP), such as the
  # sanitizers' own LeakSanitizer test, as LeakSanitizer runs at exit on
  # Linux only (test/sanitizers/sanitizer_test.rb), and the file dialog
  # tests that answer zenity (test/native/file_dialog_test.rb). Lövetest's
  # isEnabled, getName, and getData sensor tests skip too where the machine
  # has neither an accelerometer nor a gyroscope
  # (test/lovetest/tests/sensor.rb), which this asks the machine, opening
  # the sensor module as the suite will.
  def test_the_native_suite_passes_under_the_sanitizers
    task = Rake::Task["test:native"].tap(&:reenable)
    failure = nil
    out, err = capture_subprocess_io do
      task.invoke
    rescue RuntimeError => e
      failure = e
    end

    assert_nil failure, "#{failure&.message}\n#{out}\n#{reported(err)}"
    EngineHelper.open_modules(:Sensor)
    sensorless = %i[accelerometer gyroscope].none? { |sensor_type| Lota::Sensor.sensor?(sensor_type) }
    skips = LovetestSkips.expected + (TestHome::LINUX ? 0 : off_linux_skips) + (sensorless ? 3 : 0)
    assert_match(/^\d+ runs, \d+ assertions, 0 failures, 0 errors, #{skips} skips$/, out)
    assert_includes err, "#{SanitizedBuild::PRELOADS.fetch(ENGINE_PLATFORM)}="
  end
end
