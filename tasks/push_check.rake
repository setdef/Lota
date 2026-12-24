# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "gate"
require_relative "push_check"

desc "Build what the tests load, then run the pre-push hook's checks over the commits of RANGE (default: the unpushed ones)"
task :push_check, [:range] do |_task, args|
  check = PushCheck.of(Dir.pwd, args[:range] || red_before_green_range)
  rake = [RbConfig.ruby, Gem.bin_path("rake", "rake")]
  record_coverage
  result = check.run(out: $stdout, clock: Gate) do |step, ends|
    Gate::Child.new([*rake, step.name], environment: { PushCheck::ENDS => ends.to_s })
  end
  case result
  when :passed then puts "push_check: every check passed"
  when :unfinished then exit PushCheck::UNFINISHED
  else abort "❌ push_check failed; the check that failed says why"
  end
end

namespace :push_check do
  task build: %w[sources:fetch compile]
end

# The most files each RuboCop takes where several run at once.
RUBOCOP_FILES = 150

namespace :rubocop do
  desc "Run RuboCop over the files the commits of RANGE (default: the unpushed ones) change, or all if they change its settings"
  task :changed, [:range] do |_task, args|
    files = PushCheck.of(Dir.pwd, args[:range] || red_before_green_range).linted
    next puts("rubocop: no file for it") if files.empty?

    # RuboCop inspects files at once by forking, so where Ruby can't fork,
    # as on Windows, several of them share a long list.
    slices = Process.respond_to?(:fork) ? [files] : files.each_slice(RUBOCOP_FILES).to_a
    if slices.one?
      require "rubocop"
      next if RuboCop::CLI.new.run(["--force-exclusion", *files]).zero?
    else
      children = slices.map { |slice| Gate::Child.new([RbConfig.ruby, Gem.bin_path("rubocop", "rubocop"), "--force-exclusion", *slice]) }
      children.each { |child| child.finish_by(Float::INFINITY) }
      children.each { |child| puts child.output }
      next if children.all? { |child| child.status.success? }
    end
    abort "❌ rubocop failed; bundle exec rake lint:fix:rubocop rewrites what is marked [Correctable], as CI's quick gate does"
  end
end
