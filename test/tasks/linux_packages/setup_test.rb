# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../tree_helper"
require_relative "../../../tasks/linux_packages/setup"
require "stringio"

# Setup chooses between the packages a computer has and the unpacked ones.
class LinuxPackagesSetupTest < Minitest::Test
  include TreeHelper

  Missing = Struct.new(:names, :glibc) do
    def glibc?(version) = Gem::Version.new(glibc) >= Gem::Version.new(version)
    def missing(_list) = names
    def advice(missing) = "install #{missing.join(' ')}"
  end

  # Unpacked packages, and links that record what they were told.
  class Recorder
    attr_reader :calls

    def initialize = @calls = []
    def root = "/cache/jammy"

    def unpack
      @calls << :unpack
      root
    end

    def make(root) = @calls << [:make, root]
    def remove = @calls << :remove
  end

  # What Setup asked for on a computer that lacks +missing+, and said.
  def set_up(missing, cpu: "x86_64", glibc: "2.39")
    recorder = Recorder.new
    out = StringIO.new
    LinuxPackages::Setup.new(computer: Missing.new(missing, glibc), packages: recorder, links: recorder, cpu:, out:).run
    [recorder.calls, out.string]
  end

  def test_a_computer_with_every_package_uses_them
    assert_equal [[:remove], ""], set_up([])
  end

  def test_a_computer_without_some_uses_the_unpacked_ones_and_says_how_not_to
    calls, said = set_up(%w[xvfb openbox])

    assert_equal [:unpack, [:make, "/cache/jammy"]], calls
    assert_includes said, "/cache/jammy"
    assert_includes said, "install xvfb openbox"
  end

  def test_another_processor_has_none_pinned_so_setup_stops_with_the_command
    error = assert_raises(LinuxPackages::Failure) { set_up(%w[xvfb], cpu: "aarch64") }

    assert_includes error.message, "install xvfb"
  end

  def test_an_older_glibc_than_the_packages_were_built_with_stops_setup_too
    assert_equal :unpack, set_up(%w[xvfb], glibc: "2.35").first.first

    error = assert_raises(LinuxPackages::Failure) { set_up(%w[xvfb], glibc: "2.31") }

    assert_includes error.message, "glibc 2.35 or newer"
  end

  def test_the_cache_follows_xdg_cache_home_or_falls_back_to_the_homes_cache
    assert_equal "/x/lota/packages", LinuxPackages::Setup.cache({ "XDG_CACHE_HOME" => "/x" }, home: "/h")
    assert_equal "/h/.cache/lota/packages", LinuxPackages::Setup.cache({ "XDG_CACHE_HOME" => "relative" }, home: "/h")
  end

  # A checkout whose lock pins nothing, on a computer that lacks +missing+.
  def start(missing)
    in_tree do |dir|
      write(dir, LinuxPackages::LOCK, "https://packages.test/\n")
      write(dir, "vendor/packages/env")
      status = 0
      _, error = capture_io do
        LinuxPackages::Setup.start(checkout: dir, env: { "XDG_CACHE_HOME" => "#{dir}/cache" }, cpu: "aarch64",
          computer: Missing.new(missing, "2.39"))
      rescue SystemExit => e
        status = e.status
      end
      yield status, error, dir
    end
  end

  def test_started_on_a_computer_with_every_package_it_leaves_the_checkout_with_those
    start([]) do |status, _error, dir|
      assert_equal 0, status
      refute File.exist?(File.join(dir, "vendor/packages"))
    end
  end

  def test_started_where_the_packages_cannot_be_had_it_ends_with_why
    start(%w[xvfb]) do |status, error|
      assert_equal 1, status
      assert_match(/\A❌ Packages that Lota builds with are missing/, error)
    end
  end
end
