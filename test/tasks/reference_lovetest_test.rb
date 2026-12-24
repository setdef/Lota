# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/reference_lovetest"
require "rbconfig"
require "stringio"
require "tmpdir"

# rake reference:lovetest, with a stand-in for the reference love that
# writes the report Lövetest would, from the folder it is given.
class ReferenceLovetestTest < Minitest::Test
  def test_a_run_with_no_failure_prints_the_report_of_a_copy_of_lovetest
    lovetest("<!-- PASSED 3 || FAILED 0 || SKIPPED 1 || TIME 0.5 -->") do |testing, runner, out|
      runner.run

      assert_includes out.string, "FAILED 0"
      refute_path_exists File.join(testing, "output/lovetest_all.md")
    end
  end

  def test_a_failed_test_fails_the_run
    lovetest("<!-- PASSED 3 || FAILED 2 || SKIPPED 1 || TIME 0.5 -->") do |_testing, runner, _out|
      error = assert_raises(ReferenceLovetest::Failure) { runner.run }

      assert_includes error.message, "2 of Lövetest's tests failed"
    end
  end

  def test_a_love_that_writes_no_report_fails_the_run_even_after_an_earlier_report
    lovetest(nil) do |testing, runner, _out|
      File.write(File.join(testing, "output/lovetest_all.md"), "<!-- PASSED 3 || FAILED 0 || SKIPPED 1 -->")
      error = assert_raises(ReferenceLovetest::Failure) { runner.run }

      assert_includes error.message, "no report"
    end
  end

  # LÖVE's recording test fails with no device that records; ALSA's null
  # device is one, and no microphone.
  def test_lovetest_records_from_alsas_null_device_on_linux_and_nowhere_else
    { "x86_64-linux" => TestAudio::RECORDS, "arm64-darwin25" => TestAudio::PLAYS }.each do |platform, settings|
      lovetest("<!-- PASSED 1 || FAILED 0 || SKIPPED 0 -->", platform:) do |_testing, runner, _out, heard|
        runner.run

        assert_equal settings, File.read(heard)
      end
    end
  end

  private def lovetest(report, platform: RUBY_PLATFORM)
    Dir.mktmpdir do |directory|
      testing = File.join(directory, "testing")
      FileUtils.mkdir_p(File.join(testing, "output"))
      love = File.join(directory, "love")
      heard = File.join(directory, "alsoft_conf")
      File.write(love, <<~RUBY, perm: 0o755)
        #!#{RbConfig.ruby}
        File.write(#{heard.inspect}, ENV.fetch("ALSOFT_CONF"))
        report = #{report.inspect}
        File.write(File.join(ARGV.fetch(0), "output/lovetest_all.md"), report) if report
      RUBY
      out = StringIO.new
      yield testing, ReferenceLovetest.new(love:, testing:, root: File.join(directory, "run"), out:, platform:), out, heard
    end
  end
end
