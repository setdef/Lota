# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"

# The pre-push hook's Ruby as the hook runs it, tasks/prepush.rb as a
# program, with git's refs on its standard input, in a repository of its
# own. It runs bundle exec rake push_check there, which loads Lota's own
# tasks/push_check.rake and runs real RuboCop over the files the push
# changes. The repository's Rakefile stands in for the checks RuboCop
# does not do, each of which records that it ran and fails as the test
# asks. So these tests fail when the hook passes a push it never checked:
# one whose checks did not run, or failed.
class PrePushHookTest < Minitest::Test
  include TreeHelper

  PREPUSH = File.join(ROOT, "tasks/prepush.rb")

  # The checks push_check runs that are not RuboCop: each records its
  # name in PUSH_CHECK_LOG, and aborts or raises when PUSH_CHECK_FAIL
  # names it, as a rake task fails.
  RAKEFILE = <<~RUBY
    # frozen_string_literal: true

    load ENV.fetch("LOTA_PUSH_CHECK_RAKE")

    def stand_in(name)
      File.open(ENV.fetch("PUSH_CHECK_LOG"), "a") { |log| log.puts(name) }
      case ENV.fetch("PUSH_CHECK_FAIL", "")
      when "abort:\#{name}" then abort "\#{name} found a fault"
      when "raise:\#{name}" then raise "\#{name} could not start"
      end
    end

    task(:compile) { stand_in("compile") }
    namespace(:sources) { task(:fetch) { stand_in("sources:fetch") } }
    namespace(:test) do
      task(:unit) { stand_in("test:unit") }
      namespace(:at_once) { task(:built) { stand_in("test:at_once") } }
    end
    namespace(:reuse) do
      task(:changed, [:range]) { stand_in("reuse:changed") }
      task(:lint) { stand_in("reuse:lint") }
    end
    task(:steep) { stand_in("steep") }
    task(:rubycritic) { stand_in("rubycritic") }
    namespace(:rdoc) { task(:coverage) { stand_in("rdoc:coverage") } }
    namespace(:rbs) { namespace(:parity) { task(:built) { stand_in("rbs:parity:built") } } }
    namespace(:lint) do
      task(:alibi) { stand_in("lint:alibi") }
      task(:crosslint) { stand_in("lint:crosslint") }
      task(:cutter) { stand_in("lint:cutter") }
    end
    namespace(:coverage) { task(:check) { stand_in("coverage:check") } }
    def record_coverage = stand_in("record_coverage")
    namespace(:api) { task(:check, [:sha]) { stand_in("api:check") } }
    namespace(:red_before_green) do
      task(:apart, [:range]) { |_task, args| stand_in("red_before_green:apart[\#{args[:range]}]") }
    end
  RUBY

  CLEAN = <<~RUBY
    # frozen_string_literal: true

    # The game.
    module SampleGame
      LIVES = 3
    end
  RUBY

  def setup
    @tree = File.realpath(Dir.mktmpdir("lota-prepush-hook"))
    @repo = File.join(@tree, "repo")
    @log = File.join(@tree, "ran")
    run!(@tree, "git", "init", "--quiet", "--initial-branch=trunk", @repo)
    write(@repo, "Rakefile", RAKEFILE)
    write(@repo, ".rubocop.yml", "AllCops:\n  NewCops: enable\n  SuggestExtensions: false\n")
    write(@repo, "lib/sample_game.rb", CLEAN)
    write(@repo, "lib/old.rb", CLEAN)
    @base = commit("first", trailers: "")
    run!(@repo, "git", "update-ref", "refs/remotes/origin/trunk", @base)
  end

  def teardown
    FileUtils.rm_rf(@tree)
  end

  TRAILERS = "Co-Authored-By: Sample <sample@example.com>\n"

  def commit(subject, trailers: TRAILERS)
    run!(@repo, "git", "add", "--all")
    run!(@repo, "git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m",
      "#{subject}\n\nWhy it changed.\n\n#{trailers}")
    run!(@repo, "git", "rev-parse", "HEAD").strip
  end

  # Runs the hook's Ruby as .githooks/pre-push runs it, pushing +tip+ to
  # trunk, with +fail+ naming the check that fails; answers its output
  # and exit status.
  def push(tip, fail: "", remote: "origin", refs: "refs/heads/trunk #{tip} refs/heads/trunk #{@base}\n")
    Open3.capture2e(env(fail), RbConfig.ruby, PREPUSH, remote, stdin_data: refs, chdir: @repo)
  end

  def env(fail = "")
    {
      "LOTA_PREPUSH" => nil,
      "BUNDLE_GEMFILE" => File.join(ROOT, "Gemfile"),
      "LOTA_PUSH_CHECK_RAKE" => File.join(ROOT, "tasks/push_check.rake"),
      "PUSH_CHECK_LOG" => @log,
      "PUSH_CHECK_FAIL" => fail,
    }
  end

  def ran = File.exist?(@log) ? File.readlines(@log, chomp: true) : []

  def test_a_push_runs_every_check_over_the_commits_it_brings
    write(@repo, "lib/sample_game.rb", CLEAN.sub("3", "4"))
    FileUtils.rm(File.join(@repo, "lib/old.rb"))
    tip = commit("second")

    output, status = push(tip)

    assert status.success?, output
    assert_includes output, "Inspecting 1 file\n"
    assert_includes output, "push_check: rubocop:changed[#{@base}..#{tip}] passed"
    assert_equal "record_coverage", ran.first
    assert_equal "coverage:check", ran.last
    assert_equal [
      "compile",
      "lint:alibi",
      "lint:crosslint",
      "lint:cutter",
      "rbs:parity:built",
      "rdoc:coverage",
      "red_before_green:apart[#{@base}..#{tip}]",
      "reuse:changed",
      "rubycritic",
      "sources:fetch",
      "steep",
      "test:at_once",
      "test:unit",
    ], ran[1...-1].sort
    assert_operator ran.index("compile"), :<, ran.index("test:at_once"), "the tests ran before the build"
  end

  # The tests would otherwise run against what an earlier commit built.
  def test_a_build_that_fails_refuses_the_push_before_the_tests_run
    write(@repo, "lib/sample_game.rb", CLEAN.sub("3", "4"))
    tip = commit("second")

    output, status = push(tip, fail: "abort:compile")

    refute status.success?, output
    assert_includes output, "push_check: push_check:build failed"
    assert_includes ran, "compile"
    assert_empty ran & %w[test:at_once coverage:check]
  end

  # Steep reports a call to what a deleted file declared, and the REUSE
  # tool a license whose text is gone, in files the push leaves alone.
  def test_a_deleted_or_moved_file_brings_the_checks_of_what_it_leaves_behind
    write(@repo, "sig/old.rbs", "class Old\nend\n")
    write(@repo, "LICENSES/MIT.txt", "MIT License\n")
    @base = commit("add")
    FileUtils.rm(File.join(@repo, "sig/old.rbs"))
    FileUtils.mkdir_p(File.join(@repo, "doc"))
    FileUtils.mv(File.join(@repo, "LICENSES/MIT.txt"), File.join(@repo, "doc/mit.txt"))
    tip = commit("remove")

    output, status = push(tip)

    assert status.success?, output
    assert_includes ran, "steep"
    assert_includes ran, "reuse:lint"
    assert_includes ran, "api:check"
  end

  def test_a_commit_with_no_trailer_is_pushed
    write(@repo, "lib/sample_game.rb", CLEAN.sub("3", "4"))
    tip = commit("second", trailers: "")

    output, status = push(tip)

    assert status.success?, output
  end

  def test_an_offence_rubocop_finds_refuses_the_push
    write(@repo, "lib/sample_game.rb", "puts 1\n")
    tip = commit("second")

    output, status = push(tip)

    refute status.success?, output
    assert_includes output, "Style/FrozenStringLiteralComment"
    assert_includes output, "push refused: rake push_check[#{@base}..#{tip}] failed"
  end

  # A rake task fails by aborting, as a test run that fails does.
  def test_a_check_that_aborts_refuses_the_push
    write(@repo, "lib/sample_game.rb", CLEAN.sub("3", "4"))
    tip = commit("second")

    output, status = push(tip, fail: "abort:test:unit")

    refute status.success?, output
    assert_includes output, "push_check: test:unit failed"
  end

  # A rake task fails by raising, as one whose command cannot start does.
  def test_a_check_that_raises_refuses_the_push
    write(@repo, "lib/sample_game.rb", CLEAN.sub("3", "4"))
    tip = commit("second")

    output, status = push(tip, fail: "raise:reuse:changed")

    refute status.success?, output
    assert_includes output, "reuse:changed could not start"
  end

  # git names the remote as the hook's first argument, and a push that
  # brings no refs passes only when that remote holds HEAD, which origin
  # does here and upstream does not.
  def test_the_remote_is_the_one_git_names
    output, status = push(@base, remote: "upstream", refs: "")

    refute status.success?, output
    assert_includes output, "HEAD has commits upstream lacks"
  end
end
