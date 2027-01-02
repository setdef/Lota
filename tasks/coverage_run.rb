# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "fileutils"
require_relative "../test/coverage_recorder"

# A run of a checkout's tests that records what they cover.
class CoverageRun
  # Raised when no test has recorded anything.
  class NoRecord < StandardError; end

  # The folder that each process writes its record to.
  attr_reader :records

  # The folder of SimpleCov's report.
  attr_reader :report

  # [root] The checkout.
  def initialize(root)
    @root = root
    @records = File.join(root, "tmp/coverage/records")
    @report = File.join(root, "tmp/coverage/report")
  end

  # Forgets the last run, and has each test process that gets
  # +environment+ from here on record what it covers.
  def start(environment)
    FileUtils.rm_rf(@records)
    FileUtils.mkdir_p(@records)
    environment[CoverageRecorder::FOLDER] = @records
  end

  # The places that the run missed (SuiteCoverage.missed). It needs
  # SimpleCov, which no other task loads.
  def missed
    require_relative "suite_coverage"
    raise NoRecord, "no test has recorded what it covers; run bundle exec rake coverage" if
      Dir[File.join(@records, "*.json")].empty?

    SuiteCoverage.missed(@records, files: SuiteCoverage.known(@root), root: @root, report: @report)
  end
end
