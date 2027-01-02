# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../replaced_method"
require_relative "../../tasks/release"
require "digest"
require "open3"
require "rubygems/package"
require "stringio"

# Release reads what a release's checks need from the commits and tags of a
# real git repository, and assembles real gems built by RubyGems.
class ReleaseTest < Minitest::Test
  include TreeHelper
  include ReplacedMethod

  # Bundler's `release` task tags, pushes, and pushes the gem to RubyGems.
  # Only a dry run (-n), which runs nothing, may ask rake for it here.
  def test_bundlers_release_task_that_would_publish_to_rubygems_is_not_run
    out, status = Open3.capture2e("bundle", "exec", "rake", "-n", "release", chdir: File.expand_path("../..", __dir__))

    assert_predicate status, :success?, out
    assert_includes out, "Execute (dry run) release"
    refute_match(/rubygem_push|source_control_push|guard_clean|Invoke build/, out)
  end

  VERSION_RB = <<~RUBY
    module Lota
      # The gem's version, following Semantic Versioning.
      VERSION = "0.1.0"
    end
  RUBY

  # CHANGELOG.md as it stood at an old release commit: [Unreleased] empty,
  # the release's own dated section below it.
  CHANGELOG = <<~MARKDOWN
    # Changelog

    ## [Unreleased]

    ## [0.1.0] - 2026-11-03

    ### Added

    - A precompiled gem.
  MARKDOWN

  GIT = %w[git -c user.name=Test -c user.email=test@example.com].freeze

  # A repository on trunk with the files committed and the old release
  # tagged v0.1.0, with git's background maintenance off: a commit starts
  # it, and it makes and removes files under .git while in_tree removes the
  # directory, which failed on CI with ENOENT on objects/maintenance.lock.
  def repository(root)
    write(root, "lib/lota/version.rb", VERSION_RB)
    write(root, "CHANGELOG.md", CHANGELOG)
    run!(root, "git", "init", "--quiet", "--initial-branch=trunk")
    run!(root, "git", "config", "maintenance.auto", "false")
    run!(root, "git", "config", "gc.auto", "0")
    commit(root, "chore: release 0.1.0")
    tag(root, "v0.1.0")
  end

  # Commits every change, and returns the commit.
  def commit(root, message)
    run!(root, "git", "add", "--all")
    run!(root, *GIT, "commit", "--quiet", "--allow-empty", "-m", message)
    run!(root, "git", "rev-parse", "HEAD").chomp
  end

  # Tags HEAD as Cutter does, with an annotated tag made at +date+.
  def tag(root, name, date: "2026-11-12T23:30:00Z")
    _, status = Open3.capture2e({ "GIT_COMMITTER_DATE" => date }, *GIT, "tag", "--annotate", name, "-m", "Lota #{name}", chdir: root)
    assert_predicate status, :success?
  end

  # [Unreleased] listing +entries+, above the old release's section.
  def unreleased(*entries)
    CHANGELOG.sub("## [Unreleased]\n", "## [Unreleased]\n\n### Added\n\n#{entries.map { |entry| "- #{entry}\n" }.join}")
  end

  def test_a_repository_built_for_a_test_runs_no_background_git_maintenance
    in_tree do |root|
      repository(root)

      assert_equal "false", run!(root, "git", "config", "--get", "maintenance.auto").strip
      assert_equal "0", run!(root, "git", "config", "--get", "gc.auto").strip
    end
  end

  def test_version_is_what_the_files_state_in_the_working_tree_or_at_a_commit
    in_tree do |root|
      repository(root)
      write(root, "lib/lota/version.rb", VERSION_RB.sub("0.1.0", "0.2.0"))
      release = Release.new(root:)

      assert_equal "0.2.0", release.version
      assert_equal "0.1.0", release.version("HEAD")
    end
  end

  def test_a_commit_whose_files_state_no_version_is_refused
    in_tree do |root|
      repository(root)
      write(root, "lib/lota/version.rb", "module Lota\nend\n")
      bare = commit(root, "feat!: drop the version")

      assert_raises(Release::Refusal) { Release.new(root:).version(bare) }
    end
  end

  def test_trailers_are_the_values_of_one_since_a_tag
    in_tree do |root|
      repository(root)
      commit(root, "feat: one\n\nWhy.\n\nNot-breaking: Lota.a,\n Lota.b (internal)\nRefs: 1")
      commit(root, "feat: two\n\nNot-breaking: Lota.c (internal)")
      release = Release.new(root:)

      assert_equal ["Lota.c (internal)", "Lota.a, Lota.b (internal)"], release.trailers("Not-breaking", "v0.1.0", "HEAD")
      assert_empty release.trailers("Not-breaking", "HEAD", "HEAD")
    end
  end

  def test_tagged_is_the_commit_a_tag_names
    in_tree do |root|
      repository(root)
      commit(root, "feat: more")
      tag(root, "v0.2.0")
      release = Release.new(root:)

      assert_equal run!(root, "git", "rev-parse", "HEAD").chomp, release.tagged("v0.2.0")
      assert_nil release.tagged("v9.9.9")
    end
  end

  def test_previous_is_the_newest_release_before_a_commit_not_one_on_it
    in_tree do |root|
      repository(root)
      tagged = commit(root, "feat: released")
      tag(root, "v0.2.0")
      release = Release.new(root:)

      assert_equal "v0.1.0", release.previous(tagged)
      assert_equal "v0.2.0", release.previous(commit(root, "feat: after"))
    end
  end

  def test_the_newest_release_is_the_highest_version_not_the_last_by_its_letters
    in_tree do |root|
      repository(root)
      tag(root, "v0.9.0")
      tag(root, "v0.10.0")

      assert_equal "v0.10.0", Release.new(root:).previous(commit(root, "feat: after"))
    end
  end

  # A clone made without tags, and the repository it was made from.
  def without_tags(root)
    origin = File.join(root, "origin")
    repository(origin)
    clone = File.join(root, "clone")
    run!(root, "git", "clone", "--quiet", "--no-tags", origin, clone)
    [origin, Release.new(root: clone)]
  end

  def test_a_clone_without_tags_fetches_the_releases_tags_and_says_so_once
    in_tree do |root|
      origin, release = without_tags(root)
      said = StringIO.new
      2.times { release.fetch_release_tags("HEAD", url: origin, err: said) }

      assert_equal run!(origin, "git", "rev-parse", "v0.1.0^{commit}").chomp, release.tagged("v0.1.0")
      assert_equal 1, said.string.lines.size
      assert_includes said.string, "fetching the releases' tags from #{origin}"
    end
  end

  def test_release_tags_that_cannot_be_fetched_are_refused_with_the_command_that_fetches_them
    in_tree do |root|
      _, release = without_tags(root)
      gone = File.join(root, "gone")
      error = assert_raises(Release::Refusal) { release.fetch_release_tags("HEAD", url: gone, err: StringIO.new) }

      assert_includes error.message, "git fetch --tags #{gone}"
    end
  end

  # The changelog once Cutter has made the commit that CI tests as 0.1.1.
  TESTING = CHANGELOG.sub("## [0.1.0]", "## [0.1.1] - 2026-11-12\n\n### Added\n\n- First.\n\n## [0.1.0]")

  # Cutter dates a version's section first, and tags its commit once CI has
  # tested it, so nobody has the tag meanwhile.
  def test_a_version_that_ci_is_testing_has_a_section_and_no_tag_to_fetch
    in_tree do |root|
      repository(root)
      write(root, "CHANGELOG.md", TESTING)
      commit(root, "chore: release v0.1.1")
      said = StringIO.new
      Release.new(root:).fetch_release_tags("HEAD", url: File.join(root, "gone"), err: said)

      assert_empty said.string
    end
  end

  def test_added_is_what_came_since_the_release_before_dated_or_not
    in_tree do |root|
      repository(root)
      write(root, "CHANGELOG.md", unreleased("First."))
      first = commit(root, "feat: first")
      write(root, "CHANGELOG.md", TESTING)
      testing = commit(root, "chore: release v0.1.1")
      release = Release.new(root:)

      assert_equal [Changelog::Entry.new("### Added", "- First.")], release.added(first)
      assert_equal [Changelog::Entry.new("### Added", "- First.")], release.added(testing)
      tag(root, "v0.1.1")

      assert_equal [Changelog::Entry.new("### Added", "- First.")], release.added(testing)
      assert_empty release.added(commit(root, "docs: later"))
    end
  end

  # mise.lock as `mise lock` writes it, with a download of each of +rubies+,
  # a platform and a version of Ruby.
  def locked(rubies)
    rubies.map do |platform, version|
      <<~TOML
        [tools."github:outfit-rb/builds"."platforms.#{platform}"]
        url = "https://github.com/outfit-rb/builds/releases/download/v0.3.2/ruby-#{version}.#{platform}.tar.gz"
        url_api = "https://api.github.com/repos/outfit-rb/builds/releases/assets/1"

      TOML
    end.join
  end

  def test_rubies_are_the_versions_mise_lock_names_at_a_commit_each_once
    in_tree do |root|
      repository(root)
      write(root, "mise.lock", locked("macos" => "4.1.0-preview2", "x86_64_linux" => "4.1.0-preview2"))
      one = commit(root, "build: lock Ruby")
      write(root, "mise.lock", locked("macos" => "4.1.0", "arm64_linux_optin" => "4.1.1"))
      two = commit(root, "build: lock two Rubies")
      release = Release.new(root:)

      assert_equal ["4.1.0-preview2"], release.rubies(one)
      assert_equal ["4.1.0", "4.1.1"], release.rubies(two)
      assert_empty release.rubies("v0.1.0")
    end
  end

  def test_export_writes_the_files_under_a_path_as_a_commit_has_them
    in_tree do |root|
      repository(root)
      write(root, "lib/lota/version.rb", "changed since\n")
      out = File.join(root, "out")
      Release.new(root:).export("HEAD", "lib", out)

      assert_equal ["lib/lota/version.rb"], Dir.glob("**/*", base: out).select { |path| File.file?(File.join(out, path)) }
      assert_equal VERSION_RB, File.read(File.join(out, "lib/lota/version.rb"))
    end
  end

  # A real gem of +name+, +version+, and +platform+ that holds +file+, by
  # default one of Lota's app, built into +dir+, and the .sha256 file its
  # delivery writes beside it.
  def gem(dir, platform, version: "0.2.0", name: "lota", sha256: nil, file: GemKind::APP_FILE)
    spec = Gem::Specification.new do |s|
      s.name = name
      s.version = version
      s.platform = platform
      s.summary = "A test gem."
      s.authors = ["Test"]
      s.files = [file]
    end
    target = "lota-0.2.0-#{platform}.gem"
    in_tree do |files|
      write(files, file)
      Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) do
        Dir.chdir(files) { Gem::Package.build(spec, true, false, File.join(dir, target)) }
      end
    end
    File.write(File.join(dir, "#{target}.sha256"), "#{sha256 || Digest::SHA256.file(File.join(dir, target)).hexdigest}  #{target}\n")
    target
  end

  PLATFORMS = %w[arm64-darwin x86_64-linux-gnu].freeze

  # Yields the root of a tree whose files state 0.2.0, and a folder in it to
  # assemble a release in.
  def in_release
    in_tree do |root|
      write(root, "lib/lota/version.rb", VERSION_RB.sub("0.1.0", "0.2.0"))
      dir = File.join(root, "release")
      Dir.mkdir(dir)
      yield root, dir
    end
  end

  def test_assemble_replaces_each_gems_checksum_with_one_sha256sums_for_them_all
    in_release do |root, dir|
      gems = PLATFORMS.map { |platform| gem(dir, platform) }

      assert_equal gems, Release.new(root:).assemble(dir, PLATFORMS)
      assert_equal (gems + ["SHA256SUMS"]).sort, Dir.children(dir).sort
      assert_equal gems.sort.map { |g| "#{Digest::SHA256.file(File.join(dir, g)).hexdigest}  #{g}\n" }.join,
        File.read(File.join(dir, "SHA256SUMS"))
    end
  end

  def test_assemble_refuses_a_missing_platform_and_an_unexpected_file
    in_release do |root, dir|
      gem(dir, "arm64-darwin")
      write(dir, "stray.gem")

      error = assert_raises(Release::Refusal) { Release.new(root:).assemble(dir, PLATFORMS) }
      assert_match(/missing lota-0\.2\.0-x86_64-linux-gnu\.gem, lota-0\.2\.0-x86_64-linux-gnu\.gem\.sha256; unexpected stray\.gem\z/, error.message)
    end
  end

  def test_assemble_refuses_a_gem_whose_bytes_are_not_the_ones_delivery_verified
    in_release do |root, dir|
      gem(dir, "arm64-darwin", sha256: "0" * 64)

      error = assert_raises(Release::Refusal) { Release.new(root:).assemble(dir, ["arm64-darwin"]) }
      assert_match(/has SHA-256 \h{64}, not the 0{64} its delivery verified/, error.message)
      refute_path_exists File.join(dir, "SHA256SUMS")
    end
  end

  # The library gem has the name, version, and platform of the app's gem.
  def test_assemble_refuses_the_library_gem
    in_release do |root, dir|
      gem(dir, "arm64-darwin", file: "lib/lota.rb")

      error = assert_raises(Release::Refusal) { Release.new(root:).assemble(dir, ["arm64-darwin"]) }
      assert_equal "lota-0.2.0-arm64-darwin.gem is the library that Lota's app ships, not the gem of the app, which rake package:app builds",
        error.message
      refute_path_exists File.join(dir, "SHA256SUMS")
    end
  end

  # A gem built before Cutter's commit carries the version before.
  def test_assemble_refuses_a_gem_whose_specification_is_not_the_one_its_name_says
    in_release do |root, dir|
      gem(dir, "arm64-darwin", version: "0.1.0")

      error = assert_raises(Release::Refusal) { Release.new(root:).assemble(dir, ["arm64-darwin"]) }
      assert_equal "lota-0.2.0-arm64-darwin.gem holds lota 0.1.0 arm64-darwin, not lota 0.2.0 arm64-darwin", error.message
    end
  end

  def test_a_commit_that_git_cannot_find_is_refused_with_what_git_said
    in_tree do |root|
      repository(root)

      error = assert_raises(Release::Refusal) { Release.new(root:).commit("no-such") }

      assert_includes error.message, "git rev-parse --verify no-such^{commit} failed:\n"
      assert_includes error.message, "fatal"
    end
  end

  def test_export_refuses_when_git_cannot_read_the_files
    in_tree do |root|
      repository(root)
      failed = Data.define(:success?).new(false)

      error = replacing(Open3, :capture2, -> (*, **) { ["", failed] }) do
        assert_raises(Release::Refusal) { Release.new(root:).export("HEAD", "lib", File.join(root, "out")) }
      end

      assert_equal "git cat-file --batch failed in #{root}", error.message
    end
  end

  def test_a_fetch_of_tags_that_takes_too_long_is_ended_and_refused
    in_tree do |root|
      _, release = without_tags(root)
      ended = []
      child = Object.new
      child.define_singleton_method(:finish_by) { |_| false }
      child.define_singleton_method(:end_group) { ended << true }

      error = replacing(Gate::Child, :new, -> (*, **) { child }) do
        assert_raises(Release::Refusal) do
          release.fetch_release_tags("HEAD", url: "elsewhere", err: StringIO.new, limit: 9)
        end
      end

      assert_includes error.message, "(it took more than 9 seconds); run git fetch --tags elsewhere"
      assert_equal [true], ended
    end
  end

  def test_a_fetch_of_tags_that_cannot_start_says_why
    in_tree do |root|
      _, release = without_tags(root)

      replacing(Gate::Child, :new, -> (*, **) { raise Errno::ENOENT, "git" }) do
        assert_raises(Errno::ENOENT) { release.fetch_release_tags("HEAD", err: StringIO.new) }
      end
    end
  end
end
