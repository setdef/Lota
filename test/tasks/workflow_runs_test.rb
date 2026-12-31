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
# (doc/contributors/releasing.md), which commit they check out, and which the
# build cop follows.
class WorkflowRunsTest < Minitest::Test
  include TreeHelper

  # A run as the +github+ context of a workflow's expressions gives it. The
  # operators the concurrency expressions use mean the same in Ruby, but for
  # an empty string, which is false to GitHub.
  GitHub = Data.define(:workflow, :ref, :ref_type, :event_name, :run_id, :run_attempt, :repository) do
    def value(expression) = instance_eval(expression.gsub("github.", ""), __FILE__, __LINE__)

    def text(template) = template.gsub(/\$\{\{(.*?)\}\}/m) { value(Regexp.last_match(1)).to_s }

    def cancelled = false

    def startsWith(text, prefix) = text.start_with?(prefix)

    def format(template, *values) = template.gsub(/\{(\d)\}/) { values.fetch(Integer(Regexp.last_match(1))) }
  end

  def workflow(name) = YAML.safe_load_file(File.join(ROOT, ".github/workflows", name), aliases: true)

  def run_of(ref: "refs/heads/trunk", ref_type: "branch", event_name: "push", run_id: 1, run_attempt: "1",
    repository: "setdef/Lota"
  )
    GitHub.new(workflow: "CI", ref:, ref_type:, event_name:, run_id:, run_attempt:, repository:)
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

  LASTING = ["refs/heads/trunk", "refs/heads/release/1.0"].freeze

  def test_pushes_to_trunk_or_a_release_branch_share_one_full_run_that_none_of_them_cancels
    LASTING.each do |ref|
      assert_equal group("ci.yml", run_of(ref:, run_id: 1)), group("ci.yml", run_of(ref:, run_id: 2))
      refute cancels?("ci.yml", run_of(ref:)), ref
    end
  end

  # Cutter starts a run for what waits to be released, and the build cop to
  # try a commit, as a person may start one.
  def test_no_push_replaces_a_rerun_or_a_run_that_someone_or_cutter_started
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

    assert_equal group("ci.yml", run_of(ref: branch)), group("ci.yml", run_of(ref: branch, run_id: 2))
    assert cancels?("ci.yml", run_of(ref: branch))
    refute_equal group("ci.yml", run_of), group("ci.yml", run_of(ref: branch))
  end

  def test_nothing_cancels_a_tags_run
    refute cancels?("ci.yml", run_of(ref: "refs/tags/v1.0.0", ref_type: "tag"))
  end

  # Each push has a run of the quick gate, so a macOS job there would hold
  # a runner the full run waits for, once for every push.
  def test_the_run_every_push_gets_asks_for_no_mac
    refute_includes workflow("quick-gate.yml").keys, "concurrency"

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

  def condition(job, run) = run.text(workflow("ci.yml").dig("jobs", job, "if")) == "true"

  # Cutter commits a release's number and tags it in the repository whose
  # run it is, and a fork's releases aren't Lota's.
  def test_nothing_is_committed_or_released_in_a_fork
    [
      run_of(repository: "someone/Lota"),
      run_of(repository: "someone/Lota", ref: "refs/heads/release/1.0"),
      run_of(repository: "someone/Lota", ref: "refs/tags/v1.0.0", ref_type: "tag"),
    ].each do |run|
      refute condition("prepare", run), run.ref
      refute condition("release", run), run.ref
      assert condition("prepare", run.with(repository: "setdef/Lota")), run.ref
      assert condition("release", run.with(repository: "setdef/Lota")), run.ref
    end
    assert condition("prepare", run_of(repository: "someone/Lota", ref: "refs/heads/spike"))
  end

  # GitHub fails a job that names an environment its ref may not use, and
  # the build cop needs each job to run on its branches too.
  def test_only_a_run_that_can_release_names_the_environment_of_the_apps_key
    environment = -> (run) { run.text(workflow("ci.yml").dig("jobs", "release", "with", "app-environment")) }

    [*LASTING, "refs/tags/v1.0.0"].each { |ref| assert_equal "release", environment.call(run_of(ref:)), ref }
    %w[refs/heads/spike refs/heads/bisect/abc].each { |ref| assert_empty environment.call(run_of(ref:)), ref }
  end

  # Whether the job Every game compared with LÖVE runs after a gate whose
  # step set the output uncompared to +output+, or set none, for "".
  def compared?(output)
    needs = workflow("ci.yml").dig("jobs", "compared", "if")
    run_of.value(needs.sub("needs.gate.outputs.uncompared", output.inspect))
  end

  # A parity test sets the output (test/parity/gpu_hang_test.rb). Cutter
  # releases nothing from a run with a skipped job, and blames no commit for
  # one, so a later run that compares every game releases.
  def test_a_run_that_did_not_compare_every_game_skips_a_job_the_release_needs
    jobs = workflow("ci.yml").fetch("jobs")
    step = jobs.dig("gate", "steps").find { |one| one["run"] == "bundle exec rake" }

    assert_equal "${{ steps.#{step['id']}.outputs.uncompared }}", jobs.dig("gate", "outputs", "uncompared")
    assert_includes jobs.dig("release", "needs"), "compared"
    refute compared?("true")
    assert compared?("")
  end

  # A skipped job holds every release back, and a job that ran only for a
  # release would show a break days after the commit that brought it. So a
  # run on any branch builds every file of a release too.
  def test_no_job_that_a_release_waits_for_is_ever_left_out_but_for_a_comparison_that_was
    waited = workflow("ci.yml").fetch("jobs").select { |name, _| workflow("ci.yml").dig("jobs", "release", "needs").include?(name) }

    assert_equal %w[prepare compared], waited.select { |_, job| job.key?("if") }.keys
  end

  # The commits that +name+'s jobs check out where they name none of their
  # own: each checkout of Lota's, and each call of another workflow here.
  def commits(name)
    workflow(name).fetch("jobs").flat_map do |id, job|
      next [["#{name}, #{id}", job.fetch("with", {}).values_at("commit", "lota_ref").compact.first]] if job["uses"].to_s.start_with?("./")

      job.fetch("steps", []).filter_map do |step|
        with = step.fetch("with", {})
        ["#{name}, #{id}", with["ref"]] if step["uses"].to_s.start_with?("actions/checkout@") && !with.key?("repository")
      end
    end
  end

  # cutter lint reads ci.yml's own checkouts. A job of a workflow that it
  # calls would test and build the files before Cutter's commit just as
  # quietly, with the number of the last release in them.
  def test_every_workflow_a_full_run_calls_checks_out_the_commit_that_cutter_made
    calls = workflow("ci.yml").fetch("jobs").values.filter_map { |job| job["uses"].to_s[%r{\A\./\.github/workflows/(.+)\z}, 1] }.uniq
    given = commits("ci.yml").to_h.except("ci.yml, pin")
    passed = calls.flat_map { |name| commits(name) }

    assert_empty(given.reject { |_, commit| commit == "${{ needs.prepare.outputs.commit }}" })
    assert_empty(passed.reject { |_, commit| ["${{ inputs.commit }}", "${{ inputs.commit || github.sha }}"].include?(commit) })
  end

  # The jobs of every workflow here, as pairs of the workflow's file and the
  # job.
  def jobs
    Dir[File.join(ROOT, ".github/workflows/*.yml")].flat_map do |path|
      workflow(File.basename(path)).fetch("jobs").values.map { |job| [File.basename(path), job] }
    end
  end

  # Whoever moves a tag could change what its name runs here.
  def test_every_job_pins_cutter_at_a_commit
    pins = jobs.filter_map { |_, job| job["uses"].to_s[%r{\Asetdef/Cutter/.+@(.+)\z}, 1] }

    refute_empty pins
    assert_empty pins.grep_v(/\A\h{40}\z/)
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
    followed = ["ci.yml", settings.fetch("per-push-workflow")].map { |file| workflow(file).fetch("name") }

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

  # A red run of one says how a commit was tested, not that it broke anything.
  def test_nothing_that_reverts_follows_the_checks_of_the_tests
    followed = workflow("build-cop.yml").dig(true, "workflow_run", "workflows")

    %w[new-tests.yml mutation.yml].each { |file| refute_includes followed, workflow(file).fetch("name") }
    [/red_before_green/, /rake mutation(?!:)/].each { |check| refute_match check, YAML.dump(workflow("quick-gate.yml")) }
  end

  # A raised limit breaks trunk, so the build cop follows the workflow that
  # checks it, which needs every commit that may have had the limit lower.
  def test_the_quick_gate_fails_a_push_that_raises_the_limit_of_rake_mutation
    steps = workflow("quick-gate.yml").dig("jobs", "linux", "steps")

    assert_includes steps.map { |step| step["run"] }, "bundle exec rake mutation:limit"
    assert_equal 0, steps.first.dig("with", "fetch-depth")
  end

  # A run of named files has no limit, and verifies less.
  def test_the_daily_run_of_rake_mutation_changes_all_of_lib
    steps = workflow("mutation.yml").dig("jobs", "linux", "steps")

    assert_equal ["bundle exec rake mutation"], steps.filter_map { |step| step["run"] }.grep(/rake mutation/)
  end
end
