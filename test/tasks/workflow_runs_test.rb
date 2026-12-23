# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "yaml"

# Which of CI's runs wait, which GitHub cancels, and which ask for a macOS
# runner, of which GitHub's free plan gives five at once
# (doc/contributors/ci.md, "What runs on a push").
class WorkflowRunsTest < Minitest::Test
  include TreeHelper

  # A run as the +github+ context of a workflow's expressions gives it. The
  # operators the concurrency expressions use mean the same in Ruby, but for
  # an empty string, which is false to GitHub.
  GitHub = Data.define(:workflow, :ref, :ref_type, :event_name, :run_id, :run_attempt, :sha) do
    def value(expression) = instance_eval(expression.gsub("github.", ""), __FILE__, __LINE__)

    def text(template) = template.gsub(/\$\{\{(.*?)\}\}/m) { value(Regexp.last_match(1)).to_s }

    def format(template, *values) = template.gsub(/\{(\d)\}/) { values.fetch(Integer(Regexp.last_match(1))) }
  end

  def workflow(name) = YAML.safe_load_file(File.join(ROOT, ".github/workflows", name), aliases: true)

  def run_of(ref: "refs/heads/trunk", ref_type: "branch", event_name: "push", run_id: 1, run_attempt: "1")
    GitHub.new(workflow: "CI", ref:, ref_type:, event_name:, run_id:, run_attempt:, sha: "abc#{run_id}")
  end

  def group(name, run) = run.text(workflow(name).dig("concurrency", "group"))

  def cancels?(name, run) = run.text(workflow(name).dig("concurrency", "cancel-in-progress").to_s) == "true"

  # The runners the jobs of a workflow ask for, those of the workflows it
  # calls among them. A called workflow may take its runner as an input.
  def runners(name, inputs = {})
    workflow(name).fetch("jobs").values.flat_map do |job|
      next runners(File.basename(job.fetch("uses")), job.fetch("with", {})) if job.key?("uses")

      (job.fetch("runs-on") == "${{ inputs.runner }}") ? inputs.fetch("runner") : job.fetch("runs-on")
    end
  end

  def test_pushes_to_trunk_share_one_full_run_that_none_of_them_cancels
    assert_equal group("ci.yml", run_of(run_id: 1)), group("ci.yml", run_of(run_id: 2))
    refute cancels?("ci.yml", run_of)
  end

  def test_no_push_to_trunk_replaces_a_rerun_or_a_run_someone_started
    pushes = group("ci.yml", run_of)
    waiting = [
      run_of(run_attempt: "2"),
      run_of(run_attempt: "3"),
      run_of(event_name: "workflow_dispatch"),
      run_of(event_name: "workflow_dispatch", run_id: 2),
    ].map { |run| group("ci.yml", run) }

    refute_includes waiting, pushes
    assert_equal waiting.uniq, waiting
  end

  def test_a_newer_push_to_another_branch_cancels_the_run_before_it
    branch = "refs/heads/spike"

    assert_equal group("ci.yml", run_of(ref: branch, run_attempt: "2")), group("ci.yml", run_of(ref: branch, run_id: 2))
    assert cancels?("ci.yml", run_of(ref: branch))
    refute_equal group("ci.yml", run_of), group("ci.yml", run_of(ref: branch))
  end

  def test_nothing_cancels_a_tags_run
    refute cancels?("ci.yml", run_of(ref: "refs/tags/v1.0.0", ref_type: "tag", event_name: "workflow_dispatch"))
  end

  # Each push has a run of the quick gate, so a macOS job there would hold
  # a runner the full run waits for, once for every push.
  def test_the_run_every_push_gets_asks_for_no_mac
    refute_equal group("quick-gate.yml", run_of(run_id: 1)), group("quick-gate.yml", run_of(run_id: 2))

    refute_empty runners("quick-gate.yml")
    assert_empty runners("quick-gate.yml").grep(/macos/)
  end
end
