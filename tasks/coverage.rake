# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test/coverage_recorder"

# Where a run of the tests records what it covers, and SimpleCov's report.
COVERAGE_RECORDS = File.expand_path("tmp/coverage/records")
COVERAGE_REPORT = File.expand_path("tmp/coverage/report")

# Empties COVERAGE_RECORDS, and has every test task from here on, in this
# process or one it starts, record there.
def record_coverage
  rm_rf COVERAGE_RECORDS, verbose: false
  mkdir_p COVERAGE_RECORDS, verbose: false
  ENV[CoverageRecorder::FOLDER] = COVERAGE_RECORDS
end

# The places the recorded run missed (SuiteCoverage.missed). It needs
# SimpleCov, which no other task loads.
def missed_places
  require_relative "suite_coverage"
  abort "❌ coverage: no test has recorded what it covers; run bundle exec rake coverage" if
    Dir[File.join(COVERAGE_RECORDS, "*.json")].empty?

  SuiteCoverage.missed(COVERAGE_RECORDS, files: SuiteCoverage.known(Dir.pwd), root: Dir.pwd, report: COVERAGE_REPORT)
end

desc "Run the tests a push waits for, and list the files with lines or branches that they miss"
task coverage: %w[coverage:record compile test:unit test:at_once:built coverage:report]

namespace :coverage do
  task(:record) { record_coverage }

  desc "List the files with lines or branches that the last recorded run of the tests missed"
  task :report do
    counts = missed_places.transform_values { |places| places.transform_values(&:size) }
    counts.reject { |_, count| count.values.sum.zero? }.sort_by { |path, count| [-count.values.sum, path] }.each do |path, count|
      puts "#{path}: #{count.fetch('lines')} lines, #{count.fetch('branches')} branches"
    end
  end
end
