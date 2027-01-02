# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "rake_file"
require_relative "../../tasks/phone_engine"
require_relative "../../tasks/phone_gem"
require_relative "../../tasks/release"

# The tasks of tasks/phone.rake, with what they build stood in for.
class PhoneTasksTest < Minitest::Test
  include TreeHelper
  include RakeFile

  rake_file "tasks/phone.rake"

  TARGET = Lota::PhoneEngine::TARGETS.first
  ASSETS = Lota::PhoneEngine::TARGETS.map { |target| Lota::PhoneEngine.asset(target) }

  # Runs the block while the engine's build is one that notes its calls, and
  # raises +failure+ as it builds.
  def building(failure: nil, &)
    calls = @calls = []
    build = Object.new
    build.define_singleton_method(:build) { failure ? raise(failure) : calls << [:build] }
    build.define_singleton_method(:pack) { |path| calls << [:pack, path] }
    replacing(PhoneEngineBuild, :new, -> (target) { calls << [:new, target]; build }, &)
  end

  def test_engine_builds_the_target_and_packs_it_as_its_asset
    building { run_task("phone:engine", TARGET, "out") }

    assert_equal [[:new, TARGET], [:build], [:pack, File.join("out", ASSETS.first)]], @calls
  end

  def test_engine_packs_into_tmp_unless_it_is_given_a_folder
    building { run_task("phone:engine", TARGET) }

    assert_equal [:pack, File.join("tmp/phone-engine", ASSETS.first)], @calls.last
  end

  def test_engine_needs_a_target
    assert_equal "❌ Name the target: rake phone:engine[TARGET], one of #{Lota::PhoneEngine::TARGETS.join(', ')}\n",
      abort_of("phone:engine")
  end

  def test_engine_says_why_it_could_not_build
    [PhoneEngineBuild::Failure, Lota::PhoneEngine::Failure, SourceArchive::Failure, Licensing::Invalid].each do |failure|
      building(failure: failure.new("why")) { assert_equal "❌ why\n", abort_of("phone:engine", TARGET) }
    end
  end

  def test_sums_writes_and_prints_the_checksum_of_each_targets_engine
    in_tree do |dir|
      ASSETS.each { |asset| write(dir, asset, "the bytes of #{asset}") }
      out, = run_task("phone:engine:sums", dir)

      assert_equal ASSETS.to_h { |asset| [asset, Digest::SHA256.hexdigest("the bytes of #{asset}")] },
        Lota::PhoneEngine.sums(out)
      assert_equal out, File.read(File.join(dir, "SHA256SUMS"))
    end
  end

  def test_sums_refuses_a_folder_that_lacks_a_targets_engine
    in_tree do |dir|
      write(dir, ASSETS.first)

      assert_equal "❌ #{dir} lacks #{ASSETS.drop(1).join(', ')}\n", abort_of("phone:engine:sums", dir)
      refute_path_exists File.join(dir, "SHA256SUMS")
    end
  end

  def test_sums_reads_the_folder_that_engine_packs_into_unless_it_is_given_one
    in_tree do |root|
      Dir.chdir(root) do
        assert_equal "❌ tmp/phone-engine lacks #{ASSETS.join(', ')}\n", abort_of("phone:engine:sums")
      end
    end
  end

  # Runs the block while a release pins what it is asked to, or refuses for
  # the reason +refusal+.
  def pinning(refusal: nil, &)
    pinned = @pinned = []
    release = Object.new
    release.define_singleton_method(:pin_engines) do |tag, sums|
      refusal ? raise(Release::Refusal, refusal) : pinned << [tag, sums]
    end
    replacing(Release, :new, -> (root:) { pinned << root; release }, &)
  end

  def test_pin_pins_the_checksums_in_the_file_for_the_release
    in_tree do |dir|
      sums = write(dir, "SUMS", "the checksums")
      pinning do
        out, = run_task("phone:engine:pin", sums, "v1.2.3")

        assert_equal "✅ Pinned the phone bundles of v1.2.3 in ext/lota/phone/engines.txt\n", out
      end

      assert_equal [Dir.pwd, ["v1.2.3", "the checksums"]], @pinned
    end
  end

  def test_pin_needs_the_checksums_and_the_release
    [[], ["SUMS"], [nil, "v1.2.3"]].each do |arguments|
      assert_equal "❌ Name the checksums and the release: rake phone:engine:pin[SUMS,TAG]\n",
        abort_of("phone:engine:pin", *arguments)
    end
  end

  def test_pin_says_why_the_release_refused
    in_tree do |dir|
      sums = write(dir, "SUMS")
      pinning(refusal: "no") { assert_equal "❌ no\n", abort_of("phone:engine:pin", sums, "v1.2.3") }
    end
  end

  # Runs the block while laying out the gem runs the block of +build+.
  def laying_out(build, &)
    asked = @asked = []
    replacing(PhoneGem, :new, -> (**options) { asked << options; Object.new.tap { |gem| gem.define_singleton_method(:build, &build) } }, &)
  end

  def test_gem_lays_out_the_gem_and_says_where
    laying_out(-> { "the/folder" }) do
      out, = run_task("phone:gem")

      assert_equal "✅ Laid out lota #{Lota::VERSION} in the/folder\n", out
    end

    assert_equal [{ root: Dir.pwd, out: "tmp/phone" }], @asked
  end

  def test_gem_says_why_it_could_not_build_it
    laying_out(-> { raise PhoneGem::Failure, "why" }) { assert_equal "❌ why\n", abort_of("phone:gem") }
  end
end
