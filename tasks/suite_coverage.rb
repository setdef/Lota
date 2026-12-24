# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "json"
require "open3"
require "simplecov"

# What a run of the tests covers of Lota's Ruby, from the records its
# processes wrote (test/coverage_recorder.rb), merged by SimpleCov.
module SuiteCoverage
  # The Ruby files among +paths+: every one but the tests, what they run,
  # and code from elsewhere. A program with no extension names Ruby on its
  # first line, which +first_line+ answers.
  def self.files(paths, first_line:)
    paths.reject { |path| path.start_with?("test/", "vendor/", "doc/") }.select do |path|
      path.match?(/\.(?:rb|rake)\z/) || path == "Rakefile" ||
        (path.start_with?("bin/", "exe/") && first_line.call(path).to_s.match?(/\A#!.*\bruby\b/))
    end
  end

  # The same, among the files git knows in the checkout at +root+.
  def self.known(root)
    paths, status = Open3.capture2("git", "ls-files", "-z", chdir: root)
    raise ArgumentError, "git ls-files failed in #{root}" unless status.success?

    files(paths.split("\0"), first_line: -> (path) { File.open(File.join(root, path), &:gets) })
  end

  # Merges the records in the folder +records+, writes SimpleCov's report
  # to +report+, and answers the places missed: by path, for each of
  # +files+, the numbers of the lines and, with its kind, of the first line
  # of each branch that nothing ran. A file that no process loaded misses
  # all it has.
  def self.missed(records, files:, root:, report:)
    File.write(File.join(records, "files.json"), JSON.generate(tracking(files, root)))
    SimpleCov.collate(Dir[File.join(records, "*.json")]) do
      root root
      coverage_path report
      no_default_skips
      cover(*files)
      enable_coverage :branch
    end
    SimpleCov.result.files.to_h { |file| [file.project_filename.delete_prefix("/"), places(file)] }
  end

  # A record that counts nothing, and lists the files SimpleCov adds to the
  # merged ones where no process loaded them.
  private_class_method def self.tracking(files, root)
    paths = files.map { |file| File.expand_path(file, root) }
    { "tests" => { "coverage" => {}, "timestamp" => Time.now.to_i, "tracked_files" => paths } }
  end

  private_class_method def self.places(file)
    {
      "lines" => file.missed_lines.map(&:line_number),
      "branches" => file.missed_branches.map { |branch| "#{branch.start_line} (#{branch.type})" },
    }
  end
end
