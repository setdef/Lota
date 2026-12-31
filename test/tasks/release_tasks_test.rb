# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/api_check"
require_relative "../../tasks/api_diff"
require_relative "../../tasks/release"
require_relative "../../tasks/release_ruby"

# The tasks of tasks/release.rake, with a stand-in for the release, which
# ReleaseTest reads from a real repository.
class ReleaseTasksTest < Minitest::Test
  include RakeFile

  BUNDLERS = %w[release release:guard_clean release:source_control_push release:rubygem_push].freeze

  # One is missing, as a release of Bundler's could drop one.
  MISSING = "release:guard_clean"

  rake_file "tasks/release.rake", defined: BUNDLERS - [MISSING]

  # A Release that answers each call with what +answers+ has for it, and
  # records the calls.
  class FakeRelease
    attr_reader :calls

    def initialize(answers)
      @answers = answers
      @calls = []
    end

    CALLS = %i[
      commit
      fetch_release_tags
      previous
      export
      trailers
      added
      version
      rubies
      assemble
      add_engines
      add_extensions
      add_apps
      add_source_gem
].freeze

    CALLS.each do |name|
      define_method(name) do |*arguments|
        @calls << [name, *arguments]
        answer = @answers.fetch(name, nil)
        answer.respond_to?(:call) ? answer.call(*arguments) : answer
      end
    end

    # The arguments of each call of +name+.
    def asked(name) = @calls.filter_map { |called, *arguments| arguments if called == name }
  end

  # Runs the block with a fake release of +answers+, and returns it.
  def releasing(answers = {})
    release = FakeRelease.new({ commit: -> (ref) { "sha-of-#{ref}" } }.merge(answers))
    replacing(Release, :new, -> (root:) { release if root == Dir.pwd }) { yield release }
    release
  end

  # Runs the block while sig/ has +breaks+ since the last release.
  def breaking(breaks, &)
    compared = @compared = []
    diff = Data.define(:breaks)
    replacing(ApiDiff, :new, -> (old, new) { compared.push(old, new); diff.new(breaks) }, &)
  end

  def test_api_check_compares_the_signatures_at_head_with_the_last_releases
    release = releasing(previous: "v0.1.0", added: [], trailers: []) do
      breaking([]) do
        out, = run_task("api:check")

        assert_equal "✅ sig/ removes and changes nothing of Lota's API since v0.1.0\n", out
      end
    end

    assert_equal [["HEAD"]], release.asked(:commit)
    assert_equal [["sha-of-HEAD"]], release.asked(:fetch_release_tags)
    (tag, sig, old), (sha, _, new) = release.asked(:export)
    assert_equal ["v0.1.0", "sig", "sha-of-HEAD"], [tag, sig, sha]
    assert_equal [File.join(old, "sig"), File.join(new, "sig")], @compared
    refute_equal old, new
  end

  def test_api_check_takes_the_waivers_and_the_entries_of_the_commit_it_is_given
    broken = ApiDiff::Break.new("removed", "Lota::Audio.pause", "def self.pause")
    release = releasing(previous: "v0.1.0", added: [], trailers: ["Lota::Audio.pause (only Lota calls it)"]) do
      breaking([broken]) do
        out, = run_task("api:check", "abc")

        assert_includes out, "each marked in CHANGELOG.md or said to break nothing"
      end
    end

    assert_equal [["abc"]], release.asked(:commit)
    assert_equal [["Not-breaking", "v0.1.0", "sha-of-abc"]], release.asked(:trailers)
    assert_equal [["sha-of-abc"]], release.asked(:added)
  end

  def test_api_check_fails_for_a_break_that_nothing_marks
    broken = ApiDiff::Break.new("removed", "Lota::Audio.pause", "def self.pause")
    releasing(previous: "v0.1.0", added: [], trailers: []) do
      breaking([broken]) { assert_includes abort_of("api:check"), "❌ sig/ removes or changes these names" }
    end
  end

  def test_api_check_fails_without_a_release_to_compare_with
    release = releasing(added: []) do
      assert_equal "❌ no release tag comes before this commit; fetch the tags\n", abort_of("api:check", "")
    end

    assert_equal [["HEAD"]], release.asked(:commit)
    assert_empty release.asked(:trailers)
    assert_empty release.asked(:export)
  end

  def test_a_changelog_that_cannot_be_read_fails_the_task_with_why
    releasing(previous: "v0.1.0", added: -> (_) { raise Changelog::Malformed, "two sections" }, trailers: []) do
      breaking([]) { assert_equal "❌ two sections\n", abort_of("api:check") }
    end
  end

  def test_release_ruby_says_the_pinned_ruby_may_ship_in_the_version
    release = releasing(version: "1.0.0", rubies: ["4.1.0"]) do
      out, = run_task("release:ruby", "abc")

      assert_equal "✅ The Ruby that sha-of-abc pins may ship in Lota 1.0.0\n", out
    end

    assert_equal [["sha-of-abc"]], release.asked(:version)
    assert_equal [["sha-of-abc"]], release.asked(:rubies)
  end

  def test_release_ruby_reads_head_by_default_and_refuses_a_preview
    release = releasing(version: "1.0.0", rubies: ["4.1.0-preview2"]) do
      assert_includes abort_of("release:ruby"), "which is not a release"
    end

    assert_equal [["HEAD"]], release.asked(:commit)
  end

  def test_assemble_takes_the_folder_and_each_platform
    release = releasing(assemble: ["a.gem", "b.gem"]) do
      out, = run_task("release:assemble", "dir", "one", "two")

      assert_equal "✅ Assembled a.gem, b.gem, and SHA256SUMS\n", out
    end

    assert_equal [["dir", %w[one two]]], release.asked(:assemble)
  end

  { "engines" => :add_engines, "extensions" => :add_extensions }.each do |bundles, method|
    define_method("test_#{bundles}_adds_the_#{bundles}_of_one_folder_to_the_release_in_another") do
      release = releasing(method => ["a.tar.gz", "b.tar.gz"]) do
        out, = run_task("release:#{bundles}", "dir", "from")

        assert_equal "✅ Added a.tar.gz, b.tar.gz to #{File.join('dir', 'SHA256SUMS')}\n", out
      end

      assert_equal [["dir", "from"]], release.asked(method)
    end
  end

  def test_apps_adds_the_apps_of_each_platform
    release = releasing(add_apps: ["Lota.dmg"]) do
      out, = run_task("release:apps", "dir", "from", "one", "two")

      assert_equal "✅ Added Lota.dmg to #{File.join('dir', 'SHA256SUMS')}\n", out
    end

    assert_equal [["dir", "from", %w[one two]]], release.asked(:add_apps)
  end

  def test_source_builds_the_source_gem_into_the_release
    release = releasing(add_source_gem: "lota-1.2.3.gem", version: "1.2.3") do
      out, = run_task("release:source", "dir")

      assert_equal "✅ Built lota-1.2.3.gem, pinning the phone bundles of v1.2.3, into dir\n", out
    end

    assert_equal [["dir"]], release.asked(:add_source_gem)
  end

  def test_what_a_release_refuses_fails_its_task_with_why
    releasing(assemble: -> (*) { raise Release::Refusal, "no gems" }) do
      assert_equal "❌ no gems\n", abort_of("release:assemble", "dir")
    end
  end

  def test_bundlers_release_tasks_do_nothing_but_refuse
    assert_includes abort_of("release"), "rake release would publish a gem that no run has tested"
    assert_empty (BUNDLERS - ["release", MISSING]).flat_map { |name| application[name].actions }
    assert_nil application.lookup(MISSING)
  end
end
