# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rubocop/rake_task"
require "rubycritic/rake_task"
require "inch/rake"
require_relative "alibi_build"
require_relative "crosslint_build"
require_relative "push_check"
require_relative "reuse_lint"
require_relative "ruby_header"

RuboCop::RakeTask.new

# Run rubycritic in a shell to prevent it from exiting the rake process
task :rubycritic do
  sh "bundle exec rubycritic --no-browser lib sig"
end

Inch::Rake::Suggest.new("doc:suggest", "exe/**/*.rb", "lib/**/*.rb", "sig/**/*.rbs") do |suggest|
  suggest.args << ""
end

# Aborts if rake reuse:normalize_ruby would rewrite any of +paths+, which
# CI's quick gate runs and then fails for.
def refuse_unnormalized(paths)
  problems = RubyHeader.problems(Dir.pwd, paths)
  abort "❌ reuse: Ruby headers need rewriting:\n  #{problems.join("\n  ")}" unless problems.empty?
end

namespace :reuse do
  desc "Run the REUSE Tool over the files git knows, tracked or staged, to confirm REUSE compliance"
  task :lint do
    reuse = ReuseLint.new(Dir.pwd)
    refuse_unnormalized(reuse.known)
    report = reuse.check
    next puts("reuse: the #{report.files} files git knows comply with REUSE") if report.compliant?

    problems = report.problems.map { |problem| "  #{problem}" }
    abort "❌ reuse: the files git knows do not comply with REUSE:\n#{problems.join("\n")}\n" \
      "  (bundle exec rake reuse:fix adds missing headers; reuse lint in the checkout says more, and reads untracked files too)"
  rescue ReuseLint::Failure => e
    abort "❌ reuse: #{e.message}"
  end

  desc "Run the REUSE Tool over the files the commits of RANGE (default: the unpushed ones) change"
  task :changed, [:range] do |_task, args|
    changed = PushCheck.changes(Dir.pwd, args[:range] || red_before_green_range)
    refuse_unnormalized(changed)
    problems = ReuseLint.new(Dir.pwd).check_files(changed)
    unless problems.empty?
      abort "❌ reuse: files the commits change do not comply with REUSE (bundle exec rake reuse:fix adds missing " \
        "headers):\n  #{problems.join("\n  ")}"
    end

    puts "reuse: the files the commits change comply with REUSE"
  rescue ReuseLint::Failure => e
    abort "❌ reuse: #{e.message}"
  end

  desc "Add SPDX headers to files missing them"
  task :fix do
    copyright = "setdef <kerrick@setdef.com>"

    # Code files: AGPL-3.0-or-later
    code_extensions = %w[rb rbs cpp h hpp rake gemspec toml yml yaml json lock].freeze
    code_license = "AGPL-3.0-or-later"

    # Documentation files: CC-BY-SA-4.0
    doc_extensions = %w[md txt].freeze
    doc_license = "CC-BY-SA-4.0"

    # The files git knows, tracked or staged, that lack a header.
    puts "Checking for files missing REUSE headers..."
    missing_files = ReuseLint.new(Dir.pwd).check.missing

    if missing_files.empty?
      puts "All files have REUSE headers!"
    else
      missing_files.each do |file|
        ext = File.extname(file).delete(".")
        license = if code_extensions.include?(ext)
          code_license
        elsif doc_extensions.include?(ext)
          doc_license
        else
          puts "  Skipping #{file} (unknown extension: .#{ext})"
          next
        end

        puts "  Annotating #{file} with #{license}"
        sh "reuse annotate --license #{license} --copyright '#{copyright}' --skip-existing '#{file}'", verbose: false
      end
    end
  end

  desc "Normalize Ruby files: frozen_string_literal at top, SPDX in #--/#++ block"
  task :normalize_ruby do
    fixed = Dir.glob(RubyHeader::FILES).select { |file| RubyHeader.covers?(file) }.count do |file|
      content = File.read(file, encoding: Encoding::UTF_8)
      normalized = RubyHeader.normalize(content)
      next false if normalized == content

      File.write(file, normalized)
      puts "  Normalized #{file}"
      true
    end

    puts fixed.zero? ? "All Ruby files properly normalized!" : "Fixed #{fixed} files."
  end
end
task(:reuse) { Rake::Task["reuse:lint"].invoke }

namespace :lint do
  task :safe_rdoc_coverage do
    sh "bundle exec rake rdoc:coverage"
  end

  task docs: %w[safe_rdoc_coverage rubycritic reuse:lint]
  task code: %w[rubocop rubycritic]
  task licenses: %w[reuse:lint]
  task all: %w[docs code licenses rbs workflows changelog alibi crosslint]

  # actionlint runs shellcheck over each step's script only when it finds
  # it, and passes without a word when it does not, so a missing shellcheck
  # fails here instead.
  desc "Check the GitHub Actions workflows with actionlint, and their scripts with shellcheck"
  task :workflows do
    shellcheck = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { |dir| File.join(dir, "shellcheck") }
      .find { |path| File.executable?(path) }
    abort "❌ lint:workflows needs shellcheck on PATH; mise install puts it there" unless shellcheck

    sh "actionlint", "-shellcheck=#{shellcheck}"
  end

  # A heading Cutter doesn't read, or an entry above the first heading,
  # stops every release until someone notices, so the pre-push hook runs
  # this too (tasks/push_check.rb).
  desc "Check CHANGELOG.md and .config/cutter.yml by the rules Cutter releases by"
  task :changelog do
    next puts("lint:changelog: Cutter has no command line for Windows on ARM64; CI checks it") if
      RbConfig::CONFIG["arch"].start_with?("aarch64-mingw")

    sh "cutter", "lint"
  end

  desc "Check that each switched-off check has its alibi in .config/alibi/"
  task :alibi do
    missing = AlibiBuild.missing
    next puts("lint:alibi: #{missing}; CI checks it") if missing

    sh "alibi"
  end

  desc "Check the rules about how files relate that .config/crosslint/ states"
  task :crosslint do
    missing = CrossLintBuild.missing
    next puts("lint:crosslint: #{missing}; CI checks it") if missing

    sh "crosslint", "check"
  end

  namespace :fix do
    desc "Auto-fix RuboCop offenses (most aggressive)"
    task :rubocop do
      sh "bundle exec rubocop --autocorrect-all"
    end

    desc "Add SPDX headers and normalize Ruby file structure"
    task reuse: %w[reuse:fix reuse:normalize_ruby]

    desc "Run all auto-fix tasks"
    task all: %w[lint:fix:rubocop lint:fix:reuse]
  end
end

desc "Run all lint auto-fix tasks"
task("lint:fix") { Rake::Task["lint:fix:all"].invoke }

# Aliases for convenience
task "rubocop:autocorrect_all" => "lint:fix:rubocop"

desc "Run all lint tasks"
task(:lint) { Rake::Task["lint:all"].invoke }
