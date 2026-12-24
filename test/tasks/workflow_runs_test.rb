# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "yaml"

# Which of CI's runs wait, which GitHub cancels, which ask for a macOS
# runner, of which GitHub's free plan gives five at once
# (doc/contributors/ci.md, "What runs on a push"), which may release
# (doc/contributors/releasing.md), and which the build cop follows.
class WorkflowRunsTest < Minitest::Test
  include TreeHelper

  # A run as the +github+ context of a workflow's expressions gives it. The
  # operators the concurrency expressions use mean the same in Ruby, but for
  # an empty string, which is false to GitHub.
  GitHub = Data.define(:workflow, :ref, :ref_type, :event_name, :run_id, :run_attempt, :sha, :repository, :actor) do
    def value(expression) = instance_eval(expression.gsub("github.", ""), __FILE__, __LINE__)

    def text(template) = template.gsub(/\$\{\{(.*?)\}\}/m) { value(Regexp.last_match(1)).to_s }

    def cancelled = false

    def startsWith(text, prefix) = text.start_with?(prefix)

    def format(template, *values) = template.gsub(/\{(\d)\}/) { values.fetch(Integer(Regexp.last_match(1))) }
  end

  def workflow(name) = YAML.safe_load_file(File.join(ROOT, ".github/workflows", name), aliases: true)

  def run_of(ref: "refs/heads/trunk", ref_type: "branch", event_name: "push", run_id: 1, run_attempt: "1",
    repository: "setdef/Lota", actor: "someone"
  )
    GitHub.new(workflow: "CI", ref:, ref_type:, event_name:, run_id:, run_attempt:, sha: "abc#{run_id}", repository:, actor:)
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

  # It stands for a push that a workflow's token made, such as the commit
  # that records a release, so the next full run tests it with the others.
  def test_a_run_a_workflow_starts_on_trunk_waits_with_the_pushes
    started = run_of(event_name: "workflow_dispatch", actor: "github-actions[bot]", run_id: 3)

    assert_equal group("ci.yml", run_of), group("ci.yml", started)
    refute_equal group("ci.yml", run_of), group("ci.yml", started.with(run_attempt: "2"))
  end

  # What is false in the run of a commit that only records a release, which
  # changes the changelog alone and lists nothing to release.
  FALSE_ON_A_RECORD = [
    "needs.proven.outputs.proven != 'true'",
    "needs.version.outputs.version != ''",
    "needs.release.outputs.published == 'true'",
  ].freeze

  # The jobs that run then: GitHub skips a job whose if: is false, and one
  # that needs a skipped job, unless its if: asks for the job all the same.
  def jobs_on_a_record
    all = workflow("ci.yml").fetch("jobs")
    skipped = all.each_with_object([]) do |(name, job), gone|
      condition = job["if"].to_s
      next if condition.include?("cancelled()")

      gone << name if Array(job["needs"]).intersect?(gone) || FALSE_ON_A_RECORD.any? { |part| condition.include?(part) }
    end
    all.keys - skipped
  end

  def test_the_commit_that_records_a_release_tests_nothing_again
    assert_equal %w[proven next-version version release], jobs_on_a_record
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

  # clang-tidy over all of Lota's C++ takes too long for a lane of the quick
  # gate, so a push that changes what it reads learns of a refusal from a job
  # beside it, not from the full run.
  def test_the_quick_gate_runs_clang_tidy_over_what_a_push_changes
    runs = workflow("quick-gate.yml").fetch("jobs").values.flat_map { |job| job.fetch("steps", []) }.filter_map { |step| step["run"] }

    assert(runs.any? { |run| run.include?("cpp:tidy:pushed") })
  end

  def releases?(run) = run.text(workflow("ci.yml").dig("jobs", "release", "if")) == "true"

  def test_only_a_run_for_trunk_or_a_version_releases
    [
      run_of,
      run_of(event_name: "workflow_dispatch"),
      run_of(ref: "refs/heads/release/1.0"),
      run_of(ref: "refs/tags/v1.0.0", ref_type: "tag"),
    ].each { |run| assert releases?(run), run.ref }
    [
      run_of(ref: "refs/heads/spike", event_name: "workflow_dispatch"),
      run_of(ref: "refs/pull/1/merge", event_name: "pull_request"),
      run_of(repository: "someone/Lota"),
    ].each { |run| refute releases?(run), run.ref }
  end

  # Whether the job Every game compared with LÖVE runs after a gate whose
  # step set the output uncompared to +output+, or set none, for "".
  def compared?(output)
    needs = workflow("ci.yml").dig("jobs", "compared", "if")
    run_of.value(needs.sub("needs.gate.outputs.uncompared", output.inspect))
  end

  # A parity test sets the output (test/parity/gpu_hang_test.rb). Cutter
  # releases nothing from a run with a skipped job, so the skip holds the
  # release, and a later run that compares every game releases.
  def test_a_run_that_did_not_compare_every_game_skips_a_job_the_release_needs
    jobs = workflow("ci.yml").fetch("jobs")
    step = jobs.dig("gate", "steps").find { |one| one["run"] == "bundle exec rake" }

    assert_equal "${{ steps.#{step['id']}.outputs.uncompared }}", jobs.dig("gate", "outputs", "uncompared")
    assert_includes jobs.dig("release", "needs"), "compared"
    refute compared?("true")
    assert compared?("")
  end

  # A run started on a branch builds every file of a release and releases
  # none, so it needs a version though Cutter names none for it.
  def test_only_a_run_started_on_another_branch_is_a_rehearsal
    decide = workflow("ci.yml").dig("jobs", "version", "steps").find { |step| step["id"] == "decide" }
    rehearsal = -> (run) { run.text(decide.dig("env", "REHEARSAL")) }

    assert_equal "true", rehearsal.call(run_of(ref: "refs/heads/spike", event_name: "workflow_dispatch"))
    [
      run_of(ref: "refs/heads/spike"),
      run_of(event_name: "workflow_dispatch"),
      run_of(ref: "refs/heads/release/1.0", event_name: "workflow_dispatch"),
      run_of(ref: "refs/tags/v1.0.0", ref_type: "tag"),
    ].each { |run| assert_equal "false", rehearsal.call(run), run.ref }
  end

  # The jobs of every workflow here, as pairs of the workflow's file and the
  # job.
  def jobs
    Dir[File.join(ROOT, ".github/workflows/*.yml")].flat_map do |path|
      workflow(File.basename(path)).fetch("jobs").values.map { |job| [File.basename(path), job] }
    end
  end

  # Cutter releases nothing from a run whose version and release jobs pin
  # two commits of it, and whoever moves a tag of Cutter's could change what
  # a tag's name runs here.
  def test_every_job_pins_cutter_at_one_commit
    pins = jobs.filter_map { |_, job| job["uses"].to_s[%r{\Asetdef/Cutter/.+@(.+)\z}, 1] }.uniq

    assert_equal 1, pins.size, pins
    assert_match(/\A\h{40}\z/, pins.first)
  end

  # The changelog's check before a push goes by the rules of the Cutter that
  # mise.toml pins, and the release by those of the workflows'.
  def test_cutters_command_line_is_of_the_release_whose_workflows_run
    texts = Dir[File.join(ROOT, ".github/workflows/*.yml")].map { |path| File.read(path) }
    called = texts.flat_map { |text| text.scan(%r{setdef/Cutter/\S+@\h{40} # v(\S+)}).flatten }.uniq

    assert_equal called, [File.read(File.join(ROOT, "mise.toml"))[%r{^"github:setdef/Cutter" = \{ version = "([^"]+)"}, 1]]
  end

  # The key of setdef's GitHub App stands in where GitHub refuses a run's
  # token, and no token of a person's is stored.
  def test_only_the_release_and_the_build_cop_read_a_secret_and_it_is_the_apps_key
    read = jobs.flat_map { |file, job| YAML.dump(job).scan(/secrets\.(\w+)/).flatten.map { |name| [file, job["name"], name] } }

    assert_equal [["build-cop.yml", "Build cop"], ["ci.yml", "Release"]].map { |job| [*job, "RELEASE_APP_PRIVATE_KEY"] },
      read.uniq.sort
  end

  # GitHub starts the build cop by the names of the workflows it follows,
  # and Cutter reads their runs by their files.
  def test_the_build_cop_starts_after_each_workflow_it_follows
    settings = YAML.safe_load_file(File.join(ROOT, ".config/cutter.yml"))
    followed = ["ci.yml", settings.dig("build-cop", "per-push-workflow")].map { |file| workflow(file).fetch("name") }

    # YAML 1.1 reads the key "on" as true.
    assert_equal followed, workflow("build-cop.yml").dig(true, "workflow_run", "workflows")
  end

  # A game's CI calls the kit, and Lota's CI calls it as a game's does
  # before every release, which is when it needs to run.
  def test_the_ios_kit_runs_on_no_schedule
    %w[ios-kit.yml ios-kit-caller.yml].each do |name|
      # YAML 1.1 reads the key "on" as true.
      refute_includes workflow(name).fetch(true).keys, "schedule", name
    end
  end

  def test_the_automatic_revert_follows_the_workflows_the_build_cop_does
    followed = %w[build-cop.yml revert.yml].map { |name| workflow(name).dig(true, "workflow_run", "workflows") }

    assert_equal(*followed)
  end

  # Its red run says how a commit was tested, not that it broke anything.
  def test_nothing_that_reverts_follows_the_check_that_new_tests_failed_first
    name = workflow("new-tests.yml").fetch("name")

    %w[build-cop.yml revert.yml].each do |reverter|
      refute_includes workflow(reverter).dig(true, "workflow_run", "workflows"), name
    end
    refute_includes YAML.dump(workflow("quick-gate.yml")), "red_before_green"
  end
end
