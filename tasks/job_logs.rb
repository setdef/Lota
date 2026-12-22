# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "json"

# Tells a CI run that failed because GitHub's runners or a download broke
# from one a commit broke, by the raw logs of its failed jobs, for the
# automatic revert (tasks/auto_revert.rb). The raw logs come from the API,
# since gh run view --log-failed leaves out each line that holds a
# terminal escape sequence, and says nothing of it.
module JobLogs
  # Lines of a failed log that report an error.
  ERROR_LINE = /##\[error\]|Failure:|Error:/

  # Error lines that say a download or a runner broke, not the code: curl
  # exit codes, HTTP 5xx, failed downloads, DNS failures, resets, canceled
  # operations, lost runners, a job no runner ever took, and timeouts.
  OUTAGE = Regexp.union(
    /The job was not acquired by Runner/,
    /curl.? failed with exit code/,
    /Unexpected HTTP response: 5/,
    /Download failed/,
    /Could not resolve host/,
    /ECONNRESET/,
    /The operation was canceled/,
    /lost communication with the server/,
    /runner has received a shutdown signal/,
    /503 Service/,
    /502 Bad Gateway/,
    /timed out after/
  )

  # Error lines that say nothing about the code: a tool a failed step
  # never installed, and the cache report that follows any failure.
  NOISE = /Process completed with exit code 127|Report ccache/

  # Lines, not reported as errors, that show a job's download arrived
  # broken: sdkmanager could not open the Android system image it had
  # just downloaded, and the emulator step ended with only its exit
  # status as its error.
  BROKEN_DOWNLOAD = /An error occurred while preparing SDK package .*Error on ZipFile/

  # The error line a failed step always ends with, which names no cause:
  # in a job whose log shows BROKEN_DOWNLOAD, it is that outage's.
  STEP_EXIT = /##\[error\](?:The process '.*' failed|Process completed) with exit code \d+/

  # A Metal command buffer the GPU hung on, as macOS names it in what the
  # parity harness's Metal watch prints (doc/contributors/parity.md). A
  # macOS runner's GPU has hung under the reference love, which then drew
  # black frames to its run's end, so a parity test compared Lota with
  # them and failed on an innocent commit.
  GPU_HANG = /kIOGPUCommandBufferCallbackErrorHang/

  # The lines of a parity failure that head what the reference love's
  # Metal watch reported, and what Lota printed, which follows it
  # (Parity.mismatch_message, test/parity/parity_helper.rb).
  REFERENCE_WATCH = "The reference love's Metal watch reported:"
  LOTA_PRINTED = /\ALota printed/

  # The lines of Gradle's report of a failed build: the heading of each
  # failure, the line that ends the failures, the line that says a
  # configuration could not be resolved, the head of each cause listed
  # under it, and the cause that names a module (group:name:version) no
  # repository had.
  GRADLE_FAILURE = "* What went wrong:"
  GRADLE_END = /\A\* |\ABUILD FAILED/
  GRADLE_RESOLUTION = /\A> Could not resolve all (?:artifacts|files|dependencies) for configuration /
  GRADLE_CAUSE = /\A {3}> /
  GRADLE_MISSING = /\A {3}> Could not find ([^:\s]+):[^:\s]+:\S+\.\z/

  # Maven Central, the repository that holds the modules other published
  # modules depend on.
  MAVEN_CENTRAL = "https://repo.maven.apache.org/maven2/"

  # The fewest groups of modules a repository must have said it lacks
  # before its silence is an outage rather than one wrong dependency.
  UNANSWERED_GROUPS = 3

  # The lines of the gate's report (tasks/gate.rb): the heading of each
  # check's output, the heading of its table of timings, and a check's
  # row there that did not pass.
  GATE_CHECK = /\A\S+ gate: \S+ \(\d+ s/
  GATE_TIMINGS = "gate timings"
  GATE_UNPASSED = /\A  (\S+) +\d+ s  (?:FAILED|TIMED OUT)\z/

  # Minitest's heading of each failure or error, and its count of them.
  TEST_FAILURE = /\A *\d+\) (?:Failure|Error):\z/
  TEST_COUNT = /\A\d+ runs, \d+ assertions, (\d+) failures, (\d+) errors/

  # The timestamp the logs API puts before each line.
  STAMP = /\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?Z ?/

  # Terminal escape sequences: CSI sequences (colors, cursor moves) and the
  # two-character escapes.
  ANSI = %r{\e\[[0-?]*[ -/]*[@-~]|\e[@-Z\\-_]}

  # Whether every error in +log+, a failed job's, is an outage's or noise.
  # In a job whose every failed gate check failed only on the GPU's hang
  # (gpu_hang), or whose Gradle build failed only for modules a repository
  # did not give it (unanswered), those lines and the step's exit status
  # are the outage's.
  def self.outage?(log)
    lines = strip_ansi(log).lines(chomp: true)
    bare = lines.map { |line| line.sub(STAMP, "") }
    explained = gpu_hang(bare) + unanswered(bare)
    errors = lines.reject.with_index { |_, index| explained.include?(index) }.grep(ERROR_LINE)
    errors = errors.grep_v(STEP_EXIT) unless explained.empty? && lines.grep(BROKEN_DOWNLOAD).empty?
    errors.grep_v(Regexp.union(OUTAGE, NOISE, BROKEN_DOWNLOAD)).empty?
  end

  # The indexes of the +lines+ (a job's log, without escapes or
  # timestamps) of Gradle's report, when its every failure is a
  # configuration it could not resolve, and its every cause a module no
  # repository had, though Maven Central was searched for it and each
  # path that required it passes through a module Gradle resolved, whose
  # published metadata names it; and when the modules are of at least
  # UNANSWERED_GROUPS groups. Otherwise none. A module a build names
  # itself, such as one whose version a commit got wrong, is required by
  # the project alone (a project's name holds no ">"), and is the code's,
  # and so are a few modules of one or two groups, and modules never
  # searched for in Maven Central.
  def self.unanswered(lines)
    failures = lines.each_index.select { |index| lines[index] == GRADLE_FAILURE }.map { |start| gradle_failure(lines, start) }
    groups = failures.map { |failure| missing_groups(lines[failure]) }
    return [] unless !failures.empty? && groups.all? && groups.flatten.uniq.size >= UNANSWERED_GROUPS

    failures.flat_map(&:to_a)
  end

  # The range of +lines+ that holds the failure of Gradle's report that
  # starts at +start+, up to the next failure, its hints, or its verdict.
  def self.gradle_failure(lines, start)
    length = lines.drop(start + 1).index { |line| line.match?(GRADLE_END) } || (lines.size - start - 1)
    start..(start + length)
  end
  private_class_method :gradle_failure

  # The groups of the modules a +failure+ of Gradle's report could not
  # find, when it is a configuration Gradle could not resolve and every
  # cause it lists is a module no repository had, searched for in Maven
  # Central and required only through other modules; otherwise nil.
  def self.missing_groups(failure)
    heading, *causes = failure.drop(1).reject(&:empty?).slice_before(GRADLE_CAUSE).to_a
    return unless heading&.any?(GRADLE_RESOLUTION) && !causes.empty?

    groups = causes.map { |cause| unanswered_group(cause) }
    groups if groups.all?
  end

  # The group of the module a +cause+ of Gradle's report names, when it
  # is a module no repository had, Maven Central among those searched,
  # and every path that required it holds a module between the build and
  # it; otherwise nil.
  def self.unanswered_group(cause)
    group = cause.first[GRADLE_MISSING, 1]
    searched, required = cause.drop(1).map(&:strip).slice_before("Required by:").to_a
    return unless group && searched&.first == "Searched in the following locations:" && required && required.size > 1

    locations = searched.drop(1)
    group if locations.all? { |line| line.start_with?("- ") } && locations.any? { |line| line.start_with?("- #{MAVEN_CENTRAL}") } &&
      required.drop(1).all? { |path| path.include?(" > ") }
  end
  private_class_method :missing_groups, :unanswered_group

  # The indexes of the +lines+ (a job's log, without escapes or
  # timestamps) of the gate checks a hung GPU explains, when it explains
  # every check that did not pass; otherwise none. A check is explained
  # when minitest counted as many failures and errors in its output as
  # it shows, at least one, and the reference love's Metal watch reported
  # a GPU_HANG in each. A commit that breaks Lota's drawing fails with
  # the reference's GPU fine, or with only Lota's hung, and is not.
  def self.gpu_hang(lines)
    checks = lines.filter_map { |line| line[GATE_UNPASSED, 1] }.map { |name| gate_check(lines, name) }
    return [] unless !checks.empty? && checks.all? { |check| check && gpu_hung?(lines[check]) }

    checks.flat_map(&:to_a)
  end

  # The range of +lines+ that holds the output of the gate check +name+,
  # from its heading to the next check's or the table of timings, or nil.
  def self.gate_check(lines, name)
    start = lines.index { |line| line.match?(GATE_CHECK) && line.split[2] == name }
    return unless start

    length = lines.drop(start + 1).index { |line| line.match?(GATE_CHECK) || line == GATE_TIMINGS } || (lines.size - start - 1)
    start..(start + length)
  end
  private_class_method :gate_check

  # Whether every failure in a check's +output+ is a parity test's whose
  # reference love's GPU hung, and minitest counted no other.
  def self.gpu_hung?(output)
    failures = output.slice_before { |line| line.match?(TEST_FAILURE) }.drop(1)
    counted = output.sum { |line| line.match(TEST_COUNT)&.captures&.sum(&:to_i) || 0 }
    !failures.empty? && failures.size == counted && failures.all? { |failure| reference_hung?(failure) }
  end

  # Whether what the reference love's Metal watch reported in a parity
  # test's +failure+ shows a GPU_HANG.
  def self.reference_hung?(failure)
    failure.drop_while { |line| line != REFERENCE_WATCH }.drop(1).take_while { |line| !line.match?(LOTA_PRINTED) }.any?(GPU_HANG)
  end
  private_class_method :gpu_hung?, :reference_hung?

  # +log+ without its terminal escape sequences.
  def self.strip_ansi(log) = log.to_s.gsub(ANSI, "")

  # The [id, name] pairs of the failed jobs in the JSON of
  # +gh run view --json jobs+, or none if +json+ is unreadable.
  def self.failed_job_ids(json)
    jobs = JSON.parse(json.to_s).fetch("jobs", [])
    jobs.select { |job| job["conclusion"] == "failure" }.map { |job| [job["databaseId"], job["name"]] }
  rescue JSON::ParserError, TypeError
    []
  end

  # The [id, name] pairs of the jobs in the JSON of +gh run view --json
  # jobs+ that GitHub cancelled before any of their steps ran, or none if
  # +json+ is unreadable. Such a job has no log: what GitHub says of it,
  # such as that no runner ever took it, is in its check run's
  # annotations (annotation_log).
  def self.unstarted_job_ids(json)
    jobs = JSON.parse(json.to_s).fetch("jobs", [])
    jobs.select { |job| job["conclusion"] == "cancelled" && job["steps"] == [] }.map { |job| [job["databaseId"], job["name"]] }
  rescue JSON::ParserError, TypeError
    []
  end

  # What stands for the log of the job +name+ that never started: each
  # failure annotation in +json+ (its check run's annotations, as the API
  # returns them) as an error line. When +json+ is unreadable or holds
  # none, a line that is no outage's, so that an unseen job never lets a
  # run pass as an outage.
  def self.annotation_log(json, name)
    messages = JSON.parse(json.to_s).select { |note| note["annotation_level"] == "failure" }.map { |note| note["message"] }
    messages = ["job #{name} never started, and GitHub gave no reason"] if messages.empty?
    messages.map { |message| "##[error]#{message}\n" }.join
  rescue JSON::ParserError, TypeError, NoMethodError
    "##[error]the annotations of job #{name}, which never started, could not be read\n"
  end
end
