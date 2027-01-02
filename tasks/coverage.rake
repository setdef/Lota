# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "committed_floors"
require_relative "coverage_floors"
require_relative "coverage_run"

# The run of the tests that the tasks below record and read.
COVERAGE = CoverageRun.new(Dir.pwd)

# This system's floors. Each has a file of its own, since each has lines
# that only it runs.
COVERAGE_FLOORS = { /darwin/ => "macos", /mingw/ => "windows", /linux/ => "linux" }
  .find { |system, _| RUBY_PLATFORM.match?(system) }.last.then { |name| File.expand_path(".config/coverage/#{name}.yml") }

# The places the recorded run missed (CoverageRun#missed).
def missed_places
  COVERAGE.missed
rescue CoverageRun::NoRecord => e
  abort "❌ coverage: #{e.message}"
end

desc "Run the unit tests and test:at_once, and check that they miss no more of any file than its floor allows"
task coverage: %w[coverage:record compile test:unit test:at_once:built coverage:check]

namespace :coverage do
  task(:record) { COVERAGE.start(ENV) }

  desc "Check the last recorded run of the tests against the coverage floors in .config/coverage"
  task :check do
    problems = CoverageFloors.read(COVERAGE_FLOORS).problems(missed_places)
    next puts("coverage: no file misses more than its floor allows") if problems.empty?

    abort "❌ coverage: the tests miss code that they have to run:\n  #{problems.join("\n  ")}\n" \
      "Test it, or take it out. Each number is a line of the file; #{COVERAGE.report}/index.html shows them all."
  end

  desc "Check that the commits of RANGE (default: the unpushed ones) let no file miss more than before"
  task :floors, [:range] do |_task, args|
    lifted = CommittedFloors.new(Dir.pwd, args[:range] || red_before_green_range).lifted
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
    CoverageFloors.read(COVERAGE_FLOORS).raised(missed_places).write(COVERAGE_FLOORS)
    puts "coverage: wrote #{COVERAGE_FLOORS}"
  end
end
