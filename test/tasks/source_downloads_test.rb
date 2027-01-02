# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../replaced_method"
require_relative "../../tasks/source_downloads"
require "stringio"

# SourceDownloads, with stand-ins for the archives, LÖVE's builds, and the
# cache, notes what each platform downloads, where.
class SourceDownloadsTest < Minitest::Test
  include ReplacedMethod

  Source = Data.define(:path, :url, :sha256)

  SOURCES = [
    Source.new("vendor/sources/a.tar", "https://example.com/a", "aa"),
    Source.new("vendor/sources/b.tar",
      "https://example.com/b", "bb"),
].freeze

  # Notes what it fetches, under +name+.
  Fetching = Data.define(:name, :calls) do
    def fetch = calls << name
  end

  # A cache at "the/cache" that notes the paths that it shares.
  Cache = Data.define(:calls) do
    def share(paths)
      calls << [:share, *paths]
      yield "the/cache"
    end
  end

  def fetched(platform)
    calls = []
    downloads = SourceDownloads.new(SOURCES, platform:, linux: "vendor/sources/linux",
      linux_build: -> (root) { Fetching.new("Linux's into #{root}", calls) },
      windows_build: Fetching.new("Windows'", calls), out: @out = StringIO.new)
    archive = -> (source, root:, out:) { Fetching.new("#{source.path} into #{root}#{' silently' unless out}", calls) }
    replacing(SourceArchive, :new, archive) { downloads.fetch("the/checkout", Cache.new(calls)) }
    calls
  end

  def test_macos_shares_the_gems_archives_through_the_cache
    assert_equal [
      [:share, "vendor/sources/a.tar", "vendor/sources/b.tar"],
      "vendor/sources/a.tar into the/cache",
      "vendor/sources/b.tar into the/cache",
    ], fetched("macos")
  end

  def test_linux_shares_what_loves_dependencies_build_from_too
    assert_equal [
      [:share, "vendor/sources/a.tar", "vendor/sources/b.tar", "vendor/sources/linux"],
      "vendor/sources/a.tar into the/cache",
      "vendor/sources/b.tar into the/cache",
      "Linux's into the/cache",
    ], fetched("linux")
  end

  def test_windows_downloads_into_the_checkout
    assert_equal [
      "vendor/sources/a.tar into the/checkout",
      "vendor/sources/b.tar into the/checkout",
      "Windows'",
    ], fetched("windows")
  end

  def test_each_archive_is_printed_with_its_address_and_checksum
    fetched("macos")

    assert_equal "✅ vendor/sources/a.tar is https://example.com/a, SHA-256 aa\n" \
      "✅ vendor/sources/b.tar is https://example.com/b, SHA-256 bb\n", @out.string
  end
end
