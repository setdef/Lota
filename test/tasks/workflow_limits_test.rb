# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "yaml"

# A commit that hangs a job has to fail it, since Cutter's build cop blames no
# commit for a job that GitHub canceled, as it cancels one that runs past the
# job's own limit. So in the workflows the build cop follows, each step that
# can run the commit's code has a limit, which fails the job when the step
# runs past it (doc/contributors/ci.md, "Time limits").
class WorkflowLimitsTest < Minitest::Test
  include TreeHelper

  # The minutes a job's limit leaves, beside its longest step's, for the steps
  # before that one, so that the step's limit ends a hang and not the job's.
  ROOM = 30

  # GitHub's limit on a job that sets none.
  GITHUB_LIMIT = 360

  def yaml(path) = YAML.safe_load_file(File.join(ROOT, path), aliases: true)

  # The workflow at +path+ and those its jobs call.
  def with_called(path)
    calls = yaml(path).fetch("jobs").values.filter_map { |job| job["uses"].to_s[%r{\A\./(.+)\z}, 1] }
    [path, *calls.flat_map { |called| with_called(called) }]
  end

  # The jobs that can turn red a run that the build cop reads, each with its
  # workflow's file and its id. A job that may fail without failing its run
  # turns none red.
  def judged_jobs
    followed = ["ci.yml", yaml(".config/cutter.yml").dig("build-cop", "per-push-workflow")]
    paths = followed.flat_map { |file| with_called(".github/workflows/#{file}") }.uniq
    paths.flat_map do |path|
      yaml(path).fetch("jobs").filter_map do |id, job|
        ["#{path}, job #{id}", job] unless job.key?("uses") || job["continue-on-error"]
      end
    end
  end

  # Whether +step+ runs a script or an action of the commit's, or a script it
  # hands to another's action.
  def runs_the_commits_code?(step)
    return false if step["continue-on-error"]

    step.key?("run") || step["uses"].to_s.start_with?("./") || !step.dig("with", "script").nil?
  end

  def test_each_step_that_runs_a_commits_code_has_a_limit
    unlimited = judged_jobs.flat_map do |name, job|
      job.fetch("steps").select { |step| runs_the_commits_code?(step) && !step["timeout-minutes"] }
        .map { |step| "#{name}: #{step['name'] || step['uses'] || step['run'].lines.first.strip}" }
    end

    assert_empty unlimited
  end

  def test_each_jobs_limit_leaves_its_longest_steps_limit_time_to_end_it
    short = judged_jobs.filter_map do |name, job|
      longest = job.fetch("steps").filter_map { |step| step["timeout-minutes"] }.max
      limit = job.fetch("timeout-minutes", GITHUB_LIMIT)
      "#{name}: #{limit} minutes, its longest step #{longest}" if longest && limit < longest + ROOM
    end

    assert_empty short
  end
end
