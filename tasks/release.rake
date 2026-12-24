# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "tmpdir"
require_relative "api_check"
require_relative "release"
require_relative "release_version"

# Releasing (doc/contributors/releasing.md): CI runs these to build and
# check what Cutter publishes. Bundler's own release task, which pushes to
# RubyGems, is not one of these; publishing to RubyGems is the maintainer's
# alone.

# Runs the block with a Release of this repository, and aborts with its
# refusal, if it refuses.
def release_task
  yield Release.new(root: Dir.pwd)
rescue Release::Refusal, Changelog::Malformed => e
  abort "❌ #{e.message}"
end

# What sig/ removes or changes at +sha+ since +tag+, as ApiDiff finds it.
def api_breaks(release, tag, sha)
  require_relative "api_diff"
  Dir.mktmpdir("lota-api") do |dir|
    release.export(tag, "sig", File.join(dir, "old"))
    release.export(sha, "sig", File.join(dir, "new"))
    ApiDiff.new(File.join(dir, "old", "sig"), File.join(dir, "new", "sig")).breaks
  end
end

namespace :api do
  desc "Check that each break of Lota's API, as sig/ declares it, since the last release is marked in CHANGELOG.md (a commit, or HEAD)"
  task :check, [:sha] do |_task, args|
    release_task do |release|
      sha = release.commit(args[:sha].to_s.empty? ? "HEAD" : args[:sha])
      release.fetch_released_tag(sha)
      previous = release.previous(sha)
      breaks = previous ? api_breaks(release, previous, sha) : []
      waivers = previous ? release.trailers(ApiCheck::TRAILER, previous, sha) : []
      puts "✅ #{ApiCheck.verdict(previous: previous&.delete_prefix('v'), entries: release.added(sha), breaks:, waivers:)}"
    end
  end
end

namespace :release do
  desc "Check that a commit (HEAD) pins a released Ruby, as a release of VERSION needs from 1.0.0 on"
  task :ruby, [:version, :sha] do |_task, args|
    release_task do |release|
      sha = release.commit(args[:sha].to_s.empty? ? "HEAD" : args[:sha])
      ReleaseVersion.check_ruby(args.fetch(:version), release.rubies(sha))
      puts "✅ #{sha} may release as #{args.fetch(:version)}"
    end
  end

  desc "Set a version in lib/lota/version.rb and Gemfile.lock, as a release's gems are built (commits nothing)"
  task :stamp, [:version] do |_task, args|
    release_task do |release|
      release.stamp(args.fetch(:version))
      puts "✅ Stamped #{args.fetch(:version)}"
    end
  end

  desc "Check a directory holds one verified gem of a version for each platform given, and write its SHA256SUMS"
  task :assemble, [:dir, :version] do |_task, args|
    release_task do |release|
      gems = release.assemble(args.fetch(:dir), args.fetch(:version), args.extras)
      puts "✅ Assembled #{gems.join(', ')}, and #{Release::CHECKSUMS}"
    end
  end

  desc "Add the phone engines in FROM (phone-engine.yml's phone-engines artifact) to the release assembled in DIR, " \
    "checking each against FROM's SHA256SUMS, and list them in DIR's"
  task :engines, [:dir, :from] do |_task, args|
    release_task do |release|
      engines = release.add_engines(args.fetch(:dir), args.fetch(:from))
      puts "✅ Added #{engines.join(', ')} to #{File.join(args.fetch(:dir), Release::CHECKSUMS)}"
    end
  end

  desc "Add the phone extensions in FROM (phone-engine.yml's phone-extensions artifact) to the release assembled " \
    "in DIR, checking each against FROM's SHA256SUMS, and list them in DIR's"
  task :extensions, [:dir, :from] do |_task, args|
    release_task do |release|
      extensions = release.add_extensions(args.fetch(:dir), args.fetch(:from))
      puts "✅ Added #{extensions.join(', ')} to #{File.join(args.fetch(:dir), Release::CHECKSUMS)}"
    end
  end

  desc "Add Lota's app and the fuser for each platform given, from FROM's player-PLATFORM and fuser-PLATFORM " \
    "folders (fuse.yml's artifacts), to the release assembled in DIR, and list them in DIR's SHA256SUMS"
  task :apps, [:dir, :from] do |_task, args|
    release_task do |release|
      apps = release.add_apps(args.fetch(:dir), args.fetch(:from), args.extras)
      puts "✅ Added #{apps.join(', ')} to #{File.join(args.fetch(:dir), Release::CHECKSUMS)}"
    end
  end

  desc "Build the source gem of a VERSION stamped in, pinning the phone engines and extensions DIR's SHA256SUMS lists for its " \
    "release, into the release assembled in DIR, check it, and list it in DIR's SHA256SUMS"
  task :source, [:dir, :version] do |_task, args|
    release_task do |release|
      gem = release.add_source_gem(args.fetch(:dir), args.fetch(:version))
      puts "✅ Built #{gem}, pinning the phone bundles of v#{args.fetch(:version)}, into #{args.fetch(:dir)}"
    end
  end
end

# Bundler's gem_tasks, which the Rakefile requires, also defines `release`,
# which builds the gem, tags the commit, pushes it, and pushes the gem to
# RubyGems. Cutter releases Lota (doc/contributors/releasing.md), and
# publishing to RubyGems is the maintainer's alone, so `release` and the
# tasks it runs refuse here, where `rake -T` shows them beside the real ones.
BUNDLER_RELEASE_TASKS = %w[release release:guard_clean release:source_control_push release:rubygem_push].freeze
BUNDLER_RELEASE_TASKS.each { |name| Rake::Task[name].clear if Rake::Task.task_defined?(name) }

desc "Refused: CI releases the commits it proves (doc/contributors/releasing.md)"
task :release do
  abort "❌ rake release would push to RubyGems, which only the maintainer does. " \
    "CI releases each commit it proves; see doc/contributors/releasing.md"
end
