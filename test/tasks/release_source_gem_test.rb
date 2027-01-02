# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rubygems/package"
require_relative "tree_helper"
require_relative "../../tasks/release"

# A release publishes Lota's source gem beside its precompiled ones, built
# once its phone engines are, with their checksums pinned in it for that
# release, so a phone build from the gem alone fetches the engines the
# release published: Release#add_source_gem builds it from the working
# tree, checks it, and lists it in the release's SHA256SUMS. The gemspec lists files with git ls-files and
# the gem's install runs extconf.rb, so these are integration tests.
class ReleaseSourceGemTest < Minitest::Test
  include TreeHelper

  ENGINES = Lota::PhoneEngine::TARGETS.map { |target| Lota::PhoneEngine.asset(target) }

  # A clone of the files the source gem is built from, as git tracks them:
  # the real gemspec, the .rdoc_options it reads, README.rdoc, the executable
  # it names, extconf.rb, phone/engine.rb, and phone/target.rb, and a version
  # file at 0.4.0.
  def clone(root)
    %w[lota.gemspec .rdoc_options README.rdoc exe/lota ext/lota/extconf.rb ext/lota/no_build.rb ext/lota/phone/engine.rb ext/lota/phone/target.rb].each do |path|
      write(root, path, File.read(File.join(ROOT, path)))
    end
    write(root, "lib/lota/version.rb", "module Lota\n  VERSION = \"0.4.0\"\nend\n")
    git_stage(root)
    root
  end

  # The folder Release#add_engines leaves: a gem and the engines, each
  # with its line in SHA256SUMS.
  def release(root)
    names = ["lota-0.4.0-arm64-darwin.gem", *ENGINES]
    names.each { |name| write(root, "release/#{name}", name) }
    write(root, "release/SHA256SUMS", names.sort.map { |name| "#{Digest::SHA256.hexdigest(name)}  #{name}\n" }.join)
    File.join(root, "release")
  end

  def test_add_source_gem_builds_the_gem_with_the_releases_engines_pinned_and_lists_it
    in_tree do |root|
      repository = Release.new(root: clone(File.join(root, "clone")))
      dir = release(root)
      before = Lota::PhoneEngine.sums(File.read(File.join(dir, "SHA256SUMS")))

      assert_equal "lota-0.4.0.gem", repository.add_source_gem(dir)

      package = Gem::Package.new(File.join(dir, "lota-0.4.0.gem"))
      assert_equal ["lota", "0.4.0", "ruby"], [package.spec.name, package.spec.version.to_s, package.spec.platform.to_s]
      assert_includes package.spec.files, "ext/lota/phone/engines.txt"
      requirements = [package.spec.required_ruby_version, package.spec.required_rubygems_version].map(&:to_s)
      assert_equal [">= 0", ">= 0"], requirements, "a computer with no build learns why, whatever Ruby it has"
      package.extract_files(File.join(root, "unpacked"))
      pin = Lota::PhoneEngine.pin(File.read(File.join(root, "unpacked/ext/lota/phone/engines.txt")))
      assert_equal "v0.4.0", pin.release
      assert_equal before.slice(*ENGINES), pin.sums
      sums = Lota::PhoneEngine.sums(File.read(File.join(dir, "SHA256SUMS")))
      assert_equal before.merge("lota-0.4.0.gem" => Digest::SHA256.file(File.join(dir, "lota-0.4.0.gem")).hexdigest), sums
    end
  end

  # A clone that has +files+, a Hash of each path to what it holds, in place
  # of its own.
  def changed_clone(root, files)
    clone = clone(File.join(root, "clone"))
    files.each { |path, content| write(clone, path, content) }
    clone
  end

  # What add_source_gem refuses in +repository+, and lists no gem.
  def refusal_of_the_source_gem(repository, root)
    dir = release(root)
    error = assert_raises(Release::Refusal) { repository.add_source_gem(dir) }
    refute_includes File.read(File.join(dir, "SHA256SUMS")), "lota-0.4.0.gem"
    error.message
  end

  def test_add_source_gem_says_why_the_gem_could_not_be_built
    in_tree do |root|
      repository = Release.new(root: changed_clone(root, "lota.gemspec" => "raise \"no gemspec today\"\n"))

      said = refusal_of_the_source_gem(repository, root)

      assert_includes said, "building lota-0.4.0.gem failed:\n"
      assert_includes said, "no gemspec today"
    end
  end

  # A gemspec of a gem named +name+, with +files+.
  def gemspec(name, files: [])
    <<~RUBY
      Gem::Specification.new do |s|
        s.name = #{name.inspect}
        s.version = "0.4.0"
        s.summary = "A test gem."
        s.authors = ["Test"]
        s.files = #{files.inspect}
      end
    RUBY
  end

  def test_add_source_gem_refuses_a_gem_of_another_name
    in_tree do |root|
      repository = Release.new(root: changed_clone(root, "lota.gemspec" => gemspec("other")))

      assert_equal "lota-0.4.0.gem holds other 0.4.0 ruby, not lota 0.4.0 ruby",
        refusal_of_the_source_gem(repository, root)
    end
  end

  # A gem with no extension installs on any computer, with no make.
  def test_add_source_gem_refuses_a_gem_that_would_install_on_this_computer
    in_tree do |root|
      repository = Release.new(root: changed_clone(root, "lota.gemspec" => gemspec("lota")))

      assert_equal "lota-0.4.0.gem installed here; a source gem must stop and name the precompiled gems",
        refusal_of_the_source_gem(repository, root)
    end
  end

  def test_add_source_gem_refuses_a_gem_that_does_not_carry_the_pin
    in_tree do |root|
      clone = changed_clone(root, "lota.gemspec" => gemspec("lota"))
      repository = Release.new(root: clone)
      repository.define_singleton_method(:build_source_gem) do |path|
        Dir.chdir(clone) do
          Gem::DefaultUserInteraction.use_ui(Gem::SilentUI.new) do
            Gem::Package.build(Gem::Specification.load("lota.gemspec"), true, false, path)
          end
        end
      end

      assert_equal "lota-0.4.0.gem does not carry the pin ext/lota/phone/engines.txt wrote",
        refusal_of_the_source_gem(repository, root)
    end
  end

  def test_add_source_gem_refuses_a_gem_that_stops_without_its_message
    in_tree do |root|
      repository = Release.new(root: changed_clone(root, "ext/lota/extconf.rb" => "abort \"something else\"\n"))

      said = refusal_of_the_source_gem(repository, root)

      assert_includes said, "lota-0.4.0.gem did not stop with its message:\n"
      assert_includes said, "something else"
    end
  end

  # Notes each run outside the bundle.
  class Outside < OutsideBundle
    attr_reader :runs

    def initialize
      super
      @runs = 0
    end

    def run
      @runs += 1
      super
    end
  end

  # The bundle that rake runs in would hold the gem's build and install to
  # the gems in it.
  def test_add_source_gem_builds_and_installs_outside_rakes_bundle
    in_tree do |root|
      outside = Outside.new

      Release.new(root: clone(File.join(root, "clone")), outside:).add_source_gem(release(root))

      assert_equal 2, outside.runs
    end
  end
end
