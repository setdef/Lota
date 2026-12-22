# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "gate"
require_relative "push_check"

desc "Run the pre-push hook's checks over the commits of RANGE (default: the unpushed ones), building nothing"
task :push_check, [:range] do |_task, args|
  check = PushCheck.of(Dir.pwd, args[:range] || red_before_green_range)
  rake = [RbConfig.ruby, Gem.bin_path("rake", "rake")]
  passed = check.run(out: $stdout, clock: Gate) do |step|
    environment, command = PushCheck.command(step, ENV, rake:)
    Gate::Child.new(command, environment:)
  end
  next puts("push_check: every check passed") if passed

  abort "❌ push_check failed; the check that failed says why"
end

namespace :rubocop do
  # RuboCop's command line takes any number of files here, where a program
  # started on Windows takes 32,767 characters.
  desc "Run RuboCop over the files the commits of RANGE (default: the unpushed ones) change, or all if they change its settings"
  task :changed, [:range] do |_task, args|
    files = PushCheck.of(Dir.pwd, args[:range] || red_before_green_range).linted
    next puts("rubocop: no file for it") if files.empty?

    require "rubocop"
    abort "❌ rubocop failed" unless RuboCop::CLI.new.run(["--force-exclusion", *files]).zero?
  end
end
