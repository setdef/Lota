# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require "json"

# The recorder writes what a process, and every Ruby it starts, runs of
# Lota's files.
class CoverageRecorderTest < Minitest::Test
  LUA = File.expand_path("../lib/lota/lua.rb", __dir__)

  # The records that a Ruby which runs +program+ under the recorder leaves.
  def records(program, options: nil)
    Dir.mktmpdir do |folder|
      recorded = { CoverageRecorder::FOLDER => folder }
      environment = recorded.merge("RUBYOPT" => CoverageRecorder.rubyopt(options, env: recorded))

      assert system(environment, RbConfig.ruby, "-I#{File.dirname(LUA, 2)}", "-e", program), "the program failed"
      Dir[File.join(folder, "*")].map { |path| JSON.parse(File.read(path)).values.first }
    end
  end

  def test_a_record_counts_the_lines_and_branches_of_lotas_files_alone
    record, *others = records("require 'json'; require 'lota/lua'")

    assert_empty others
    assert_equal [LUA], record.fetch("coverage").keys
    assert_equal %w[branches lines], record.dig("coverage", LUA).keys.sort
    assert_includes record.dig("coverage", LUA, "lines"), 1
  end

  def test_a_ruby_that_the_program_starts_leaves_a_record_too
    assert_equal 2, records("require 'lota/lua'; system(RbConfig.ruby, '-e', 'require #{LUA.dump}', exception: true)").size
  end

  def test_a_process_that_loads_none_of_lotas_files_leaves_none
    assert_empty records("require 'json'")
  end

  # A forked child has a process ID of its own, and its parent's counts.
  def test_only_the_process_that_started_to_count_leaves_a_record
    counts = { LUA => { lines: [1], branches: {} } }
    Dir.mktmpdir do |folder|
      CoverageRecorder.finish(folder, 1, process: 2, result: -> { counts })

      assert_empty Dir.children(folder)
      CoverageRecorder.finish(folder, 1, process: 1, result: -> { counts })

      assert_equal 1, Dir.children(folder).size
    end
  end

  def test_options_get_the_recorder_once_and_only_where_a_run_records
    recorded = { CoverageRecorder::FOLDER => "records" }
    options = CoverageRecorder.rubyopt("-Ilib", env: recorded)

    assert_equal "-Ilib #{CoverageRecorder::OPTION}", options
    assert_equal options, CoverageRecorder.rubyopt(options, env: recorded)
    assert_equal CoverageRecorder::OPTION, CoverageRecorder.rubyopt(nil, env: recorded)
    assert_equal "-Ilib", CoverageRecorder.rubyopt("-Ilib", env: {})
  end

  # What a test loads into a Ruby with -r, as it does lota, is counted.
  def test_a_ruby_command_runs_the_recorder_before_its_own_options
    assert_equal ["/ruby", CoverageRecorder::OPTION, "-rlota", "-e", "1"],
      CoverageRecorder.command(["/ruby", "-rlota", "-e", "1"], ruby: "/ruby")
    assert_equal ["/love", "game"], CoverageRecorder.command(["/love", "game"], ruby: "/ruby")
  end
end
