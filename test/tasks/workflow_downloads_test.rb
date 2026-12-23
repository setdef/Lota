# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require "yaml"

# A download server that fails for a few minutes fails no job: what CI's
# workflows download, they download through bin/retry
# (doc/contributors/ci.md, "Downloads").
class WorkflowDownloadsTest < Minitest::Test
  include TreeHelper

  # A command in a workflow's script that downloads.
  DOWNLOAD = /
    \bapt-get\s+(?:update|install)\b | \bbundle\s+(?:install|lock)\b | \bbrew\s+install\b |
    sdkmanager"?\s+--install\b | \bgit\s+(?:submodule\s+update|clone|fetch)\b | \bgh\s+(?:run|release)\s+download\b |
    \bcurl\s+- | \bpip\s+install\b | gem_command\.rb\s+install\s+(?!--local) | \bgem\s+install\s+(?!--local)
  /x

  # A command that builds or runs what a job tests, though it may download
  # on its way.
  BUILD = %r{
    \bfledge\s+(?:(?:ios|android)\s+project|build)\b | \bexe/lota\s+fuse\b | \b(?:FuserApp|PlayerApp)\.new |
    \bgradlew\b | \bbuild\[@\] | \brake\b
  }x

  def yaml(path) = YAML.safe_load_file(File.join(ROOT, path), aliases: true)

  # The steps of every job of every workflow, and of every action here.
  def steps
    Dir.glob(".github/{workflows/*,actions/*/action}.yml", base: ROOT).flat_map do |path|
      parsed = yaml(path)
      jobs = parsed.fetch("jobs") { { "action" => parsed.fetch("runs") } }
      jobs.values.flat_map { |job| job.fetch("steps", []) }.map { |step| [path, step] }
    end
  end

  # Each script CI runs, with what runs it.
  def scripts
    inline = steps.filter_map { |path, step| [path, step["run"]] if step["run"] }
    inline + Dir.glob(".github/phones/*.sh", base: ROOT).map { |path| [path, File.read(File.join(ROOT, path))] }
  end

  # Each script's commands, one a line, with no comments, and with a
  # command that goes on over several lines, or that bin/retry hands to
  # bash, joined into one.
  def commands(script)
    joined = script.gsub(/\\\n\s*/, " ").gsub(%r{bin/retry bash [^']*'[^']*'}) { |command| command.tr("\n", " ") }
    joined.lines(chomp: true).reject { |line| line.strip.start_with?("#") }
  end

  # The no-compiler job installs Git before it checks bin/retry out, so
  # its script spells out the waits.
  def spelled_out?(script) = script.include?("install || { sleep 60; install; } || { sleep 180; install; }")

  def test_every_download_in_a_script_goes_through_retry
    bare = scripts.reject { |_, script| spelled_out?(script) }.flat_map do |path, script|
      commands(script).grep(DOWNLOAD).reject { |line| line.include?("bin/retry") }
        .map { |line| "#{path}: #{line.strip}" }
    end

    assert_empty bare
  end

  # bin/retry can't tell an outage from a fault, and a second try would
  # hide a fault that shows only now and then.
  def test_retry_runs_no_build
    retried = scripts.flat_map do |path, script|
      commands(script).grep(%r{bin/retry}).grep(BUILD).map { |line| "#{path}: #{line.strip}" }
    end

    assert_empty retried
  end

  # actions/checkout doesn't try a submodule's download again.
  def test_no_checkout_fetches_submodules_itself
    fetching = steps.select { |_, step| step.fetch("with", {}).key?("submodules") }.map(&:first)

    assert_empty fetching
  end
end
