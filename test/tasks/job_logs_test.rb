# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "gate_logs"
require_relative "gradle_logs"
require_relative "../../tasks/job_logs"
require "json"

# JobLogs tells a job that failed on an outage from one that failed on the
# code, from its raw log.
class JobLogsTest < Minitest::Test
  OUTAGE_LOG = <<~LOG
    build\tRun\t2026-11-09T10:00:00Z curl: (22) The requested URL returned error: 503
    build\tRun\t2026-11-09T10:00:01Z ##[error]curl failed with exit code 22
    build\tRun\t2026-11-09T10:00:02Z ##[error]Process completed with exit code 127.
  LOG

  CODE_LOG = <<~LOG
    test\tRun\t2026-11-09T10:00:00Z Failure: GameTest#test_draw [test/game_test.rb:12]
    test\tRun\t2026-11-09T10:00:01Z ##[error]Download failed
  LOG

  def test_a_log_whose_every_error_is_an_outages_is_an_outage
    assert JobLogs.outage?(OUTAGE_LOG)
  end

  def test_one_real_error_among_outage_errors_is_the_codes
    refute JobLogs.outage?(CODE_LOG)
  end

  def test_each_known_outage_is_recognized
    [
      "##[error]Unexpected HTTP response: 502",
      "Error: Could not resolve host: github.com",
      "Error: read ECONNRESET",
      "##[error]The operation was canceled.",
      "##[error]The runner lost communication with the server",
      "##[error]The runner has received a shutdown signal",
      "Error: 503 Service Unavailable",
      "Error: 502 Bad Gateway",
      "Error: step timed out after 10 minutes",
].each do |line|
      assert JobLogs.outage?(line), line
    end
  end

  def test_a_log_with_no_error_lines_is_an_outage
    assert JobLogs.outage?("nothing to see\n")
  end

  JOBS = JSON.generate(jobs: [
    { databaseId: 501, name: "Gate (linux)", conclusion: "failure" },
    { databaseId: 502, name: "Delivery", conclusion: "success" },
  ])

  ESC = "\e"

  # What sdkmanager printed when the Android system image it downloaded
  # was not a zip it could open, recorded from a phones.yml emulator job:
  # the job's only error line is its step's exit status.
  ANDROID_LOG = <<~LOG
    2026-11-09T14:34:30.1234567Z Warning: An error occurred while preparing SDK package Google APIs Intel x86_64 Atom System Image: Error on ZipFile unknown archive.
    2026-11-09T14:34:31.8431502Z error: could not connect to TCP port 5554: Connection refused
    2026-11-09T14:34:31.8455240Z ##[error]The process '/usr/bin/sh' failed with exit code 1
  LOG

  def test_a_broken_system_image_download_excuses_its_jobs_exit
    assert JobLogs.outage?(ANDROID_LOG)
    refute JobLogs.outage?("##[error]The process '/usr/bin/sh' failed with exit code 1\n")
  end

  # The runner's GPU hung under the reference love, whose frames came out
  # black, so the parity test that compared Lota's with them failed on an
  # innocent commit (GateLogs). The gate's error lines in that check, and
  # the step's exit status, are the hang's.
  def test_a_gate_whose_only_failure_is_the_reference_loves_gpu_hang_is_an_outage
    assert JobLogs.outage?(GateLogs::HUNG)
    assert JobLogs.outage?(GateLogs::HUNG.gsub(/^\S+ /, ""))
  end

  # A commit that breaks Lota's drawing fails the same test with the
  # reference's GPU fine, or with only Lota's command buffers hung, and is
  # the code's, where the reference's hang is the runner's.
  def test_a_rendering_regression_is_the_codes_even_when_lotas_gpu_hung
    regression = GateLogs.log(sections: [GateLogs.shard(failures: GateLogs.failure(reference: GateLogs::CLEAN, lota: GateLogs::CLEAN))])
    lota_hung = GateLogs.log(sections: [GateLogs.shard(failures: GateLogs.failure(reference: GateLogs::CLEAN))])
    unwatched = GateLogs.log(sections: [GateLogs.shard(failures: GateLogs.failure(reference: [], lota: GateLogs::REFERENCE_HUNG))])

    assert JobLogs.outage?(GateLogs::HUNG)
    [regression, lota_hung, unwatched].each do |log|
      refute JobLogs.outage?(log)
    end
  end

  # The hang excuses only the checks it explains: not another failure in
  # its shard, nor another check that failed or timed out, nor a log with
  # no gate report to tie the failure to its check, though alone it is an
  # outage.
  def test_a_gpu_hang_excuses_no_other_failure_in_its_job
    beside = GateLogs.shard(failures: GateLogs.failure + GateLogs.assertion, failed: 2)
    uncounted = GateLogs.shard(failures: GateLogs.failure, failed: 2)
    rubocop = ["❌ gate: rubocop (31 s)", "lib/lota.rb:3:1: C: Style/Documentation: Missing top-level documentation comment."]
    hung_lane = ["❌ gate: test:shard:native (2820 s, TIMED OUT)", "(its output so far is printed with its diagnostics above)"]
    timed_out = GateLogs.timings("test:shard:gravity_wars" => "FAILED", "test:shard:native" => "TIMED OUT")
    logs = [
      GateLogs.log(sections: [beside]),
      GateLogs.log(sections: [uncounted]),
      GateLogs.log(sections: [GateLogs.shard, rubocop], table: GateLogs.timings("test:shard:gravity_wars" => "FAILED", "rubocop" => "FAILED")),
      GateLogs.log(sections: [GateLogs.shard, hung_lane], table: timed_out),
      GateLogs.log(table: []),
      GateLogs.log(sections: [], table: GateLogs.timings),
    ]

    assert JobLogs.outage?(GateLogs::HUNG)
    logs.each_with_index do |log, index|
      refute JobLogs.outage?(log), "log #{index}"
    end
  end

  # Maven Central answered that it held none of the modules the Android
  # Gradle plugin's metadata names (GradleLogs), so the build stopped on
  # an innocent commit, and the step's exit status is the outage's.
  def test_a_gradle_build_maven_central_did_not_answer_is_an_outage
    assert JobLogs.outage?(GradleLogs::UNANSWERED)
    assert JobLogs.outage?(GradleLogs::UNANSWERED.gsub(/^\S+ /, ""))
  end

  # A commit that asks for a module that does not exist, as a typo in a
  # version the build names, makes Gradle print the same "Could not find",
  # but the build requires that module itself, and it is one module, not
  # many in unrelated groups. A build that no longer searches Maven
  # Central misses many, but none was searched for where it lives. Each is
  # the code's.
  def test_a_dependency_the_commit_got_wrong_is_the_codes
    typo = GradleLogs.missing("com.android.tools.build:gradle:9.4.11", ["buildscript of root project 'PhoneCheck'"])
    forced = GradleLogs.missing("com.google.guava:guava:33.4.0-jr", ["#{GradleLogs::PLUGIN} > com.android.tools.build:gradle-api:9.4.1"])
    logs = {
      "a module the build names" => GradleLogs.log(failures: [GradleLogs.resolution(GradleLogs.unanswered + [typo])]),
      "one module a published one names" => GradleLogs.log(failures: [GradleLogs.resolution([forced])]),
      "modules in two groups" => GradleLogs.log(failures: [GradleLogs.resolution(GradleLogs.unanswered.first(3).drop(1))]),
      "no search of Maven Central" => GradleLogs.log(failures: [GradleLogs.resolution(GradleLogs.unanswered(repositories: GradleLogs::REPOSITORIES.first(1)))]),
    }

    assert JobLogs.outage?(GradleLogs::UNANSWERED)
    logs.each do |name, log|
      refute JobLogs.outage?(log), name
    end
  end

  # The repository's silence excuses only the failure it explains: not a
  # cause Gradle gives that is no missing module, nor another failure of
  # its report, nor an error after the build, nor a log with no report.
  def test_a_repository_that_did_not_answer_excuses_no_other_failure_in_its_job
    refused = ["   > Could not resolve com.google.guava:guava:33.4.0-jre.", "      > Could not GET 'https://repo.maven.apache.org/maven2/com/google/guava/guava/33.4.0-jre/guava-33.4.0-jre.pom'. Received status code 403 from server: Forbidden"]
    logs = {
      "another cause" => GradleLogs.log(failures: [GradleLogs.resolution(GradleLogs.unanswered + [refused])]),
      "another failure" => GradleLogs.log(failures: [GradleLogs.resolution, GradleLogs::COMPILE]),
      "an error after it" => GradleLogs.log(also: ["Error: the APK was not built"]),
      "no report" => GradleLogs.log(failures: []),
      "no path" => GradleLogs.log(failures: [GradleLogs.resolution(GradleLogs.unanswered.map { |entry| entry.take_while { |line| !line.include?("Required by:") } })]),
    }

    assert JobLogs.outage?(GradleLogs::UNANSWERED)
    logs.each do |name, log|
      refute JobLogs.outage?(log), name
    end
  end

  def test_strip_ansi_removes_color_and_cursor_codes
    assert_equal "Failure: x", JobLogs.strip_ansi("#{ESC}[31;1mFail#{ESC}[0mure:#{ESC}[K x")
    assert_equal "", JobLogs.strip_ansi(nil)
  end

  def test_an_error_split_by_escape_codes_is_seen
    refute JobLogs.outage?("#{ESC}[31mFail#{ESC}[0mure: boom\n")
    assert JobLogs.outage?("##[error]#{ESC}[1mcurl failed with exit code 22#{ESC}[0m\n")
  end

  def test_failed_job_ids_pairs_ids_with_names
    assert_equal [[501, "Gate (linux)"]], JobLogs.failed_job_ids(JOBS)
    assert_empty JobLogs.failed_job_ids("not json")
  end

  # A job GitHub cancelled because no hosted runner ever took it, recorded
  # from an iOS kit run: no step ran, and no log was kept.
  UNSTARTED_JOBS = JSON.generate(jobs: [
    { databaseId: 701, name: "ios-kit / The Xcode project", conclusion: "success", steps: [{ name: "Set up job" }] },
    {
      completedAt: "2026-11-17T16:28:22Z",
      conclusion: "cancelled",
      databaseId: 702,
      name: "ios-kit / Build the project on a fresh Mac and run it in portrait",
      startedAt: "2026-11-17T16:13:21Z",
      status: "completed",
      steps: [],
    },
  ])

  # That job's check run's annotations, as the API returned them.
  NEVER_ACQUIRED = JSON.generate([
    {
      path: ".github",
      start_line: 1,
      end_line: 1,
      annotation_level: "failure",
      title: "",
      message: "The job was not acquired by Runner of type hosted even after multiple attempts",
      raw_details: "",
    },
    {
      path: ".github",
      start_line: 1,
      end_line: 1,
      annotation_level: "notice",
      title: "",
      message: "Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times.",
      raw_details: "",
    },
  ])

  def test_unstarted_job_ids_are_the_jobs_cancelled_before_any_step_ran
    jobs = JSON.generate(jobs: [
      { databaseId: 1, name: "never ran", conclusion: "cancelled", steps: [] },
      { databaseId: 2, name: "ran, then cancelled", conclusion: "cancelled", steps: [{ name: "Set up job" }] },
      { databaseId: 3, name: "failed before a step", conclusion: "failure", steps: [] },
      { databaseId: 4, name: "steps unlisted", conclusion: "cancelled" },
    ])

    assert_equal [[1, "never ran"]], JobLogs.unstarted_job_ids(jobs)
    assert_equal [[702, "ios-kit / Build the project on a fresh Mac and run it in portrait"]], JobLogs.unstarted_job_ids(UNSTARTED_JOBS)
    assert_empty JobLogs.unstarted_job_ids("not json")
  end

  def test_a_job_no_runner_ever_took_is_an_outage_and_no_other_reason_is
    log = JobLogs.annotation_log(NEVER_ACQUIRED, "portrait")

    assert_equal "##[error]The job was not acquired by Runner of type hosted even after multiple attempts\n", log
    assert JobLogs.outage?(log)
    cancelled = JSON.generate([{ annotation_level: "failure", message: "The run was canceled by @someone." }])
    notices = JSON.generate(JSON.parse(NEVER_ACQUIRED).reject { |annotation| annotation["annotation_level"] == "failure" })
    [cancelled, notices, "[]", "not json", nil].each do |json|
      refute JobLogs.outage?(JobLogs.annotation_log(json, "portrait")), json.inspect
    end
  end
end
