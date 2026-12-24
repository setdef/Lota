# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "../test/coverage_recorder"
require_relative "coverage_floors"

# Where a run of the tests records what it covers, and SimpleCov's report.
COVERAGE_RECORDS = File.expand_path("tmp/coverage/records")
COVERAGE_REPORT = File.expand_path("tmp/coverage/report")

# This system's floors. Each has a file of its own, since each has lines
# that only it runs.
COVERAGE_FLOORS = { /darwin/ => "macos", /mingw/ => "windows", /linux/ => "linux" }
  .find { |system, _| RUBY_PLATFORM.match?(system) }.last.then { |name| File.expand_path(".config/coverage/#{name}.yml") }

# Empties COVERAGE_RECORDS, and has every test task from here on, in this
# process or one it starts, record there.
def record_coverage
  FileUtils.rm_rf(COVERAGE_RECORDS)
  FileUtils.mkdir_p(COVERAGE_RECORDS)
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

desc "Run the tests a push waits for, and check that they miss no more of any file than its floor allows"
task coverage: %w[coverage:record compile test:unit test:at_once:built coverage:check]

namespace :coverage do
  task(:record) { record_coverage }

  desc "Check the last recorded run of the tests against the coverage floors in .config/coverage"
  task :check do
    # A system with no floors yet lists what they would have to allow.
    next Rake::Task["coverage:report"].invoke unless File.exist?(COVERAGE_FLOORS)

    problems = CoverageFloors.read(COVERAGE_FLOORS).problems(missed_places)
    next puts("coverage: no file misses more than its floor allows") if problems.empty?

    abort "❌ coverage: the tests miss code that they have to run:\n  #{problems.join("\n  ")}\n" \
      "Test it, or take it out. Each number is a line of the file; #{COVERAGE_REPORT}/index.html shows them all."
  end

  desc "Check that the commits of RANGE (default: the unpushed ones) let no file miss more than before"
  task :floors, [:range] do |_task, args|
    before, after = (args[:range] || red_before_green_range).split("..", 2)
    renames, = Open3.capture2("git", "diff", "--find-renames", "--diff-filter=R", "--name-status", "-z", before, after)
    renamed = renames.split("\0").each_slice(3).to_h { |_, old, new| [new, old] }
    lifted = Dir[".config/coverage/*.yml"].flat_map do |path|
      older, _error, status = Open3.capture3("git", "show", "#{before}:#{path}")
      next [] unless status.success?

      CoverageFloors.read(path).lifted(CoverageFloors.parse(older), renamed:).map { |line| "#{path}: #{line}" }
    end
    next puts("coverage: no floor allows more than it did") if lifted.empty?

    abort "❌ coverage: the floors only ever allow fewer misses:\n  #{lifted.join("\n  ")}\nTest the code that they allow for."
  end

  desc "List the files with lines or branches that the last recorded run of the tests missed"
  task :report do
    counts = missed_places.transform_values { |places| places.transform_values(&:size) }
    counts.reject { |_, count| count.values.sum.zero? }.sort_by { |path, count| [-count.values.sum, path] }.each do |path, count|
      puts "#{path}: #{count.fetch('lines')} lines, #{count.fetch('branches')} branches"
    end
  end

  desc "Lower what the coverage floors in .config/coverage allow to what the last recorded run of the tests missed"
  task :raise do
    File.write(COVERAGE_FLOORS, CoverageFloors.read(COVERAGE_FLOORS).raised(missed_places).to_s)
    puts "coverage: wrote #{COVERAGE_FLOORS}"
  end
end
