# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "source_archive"

# What rake sources:fetch downloads on a platform: the source archives that
# the precompiled gem carries, and what LÖVE's dependencies build from where
# Lota builds them, on Linux and Windows.
class SourceDownloads
  # [sources] The gem's archives, each a Licensing::Source.
  # [platform] The platform, as EngineSources.platform has it.
  # [linux] The folder that Linux's downloads go in, relative to a root.
  # [linux_build] Called with a root, answers the LinuxBuild that downloads
  #               into that folder there.
  # [windows_build] The WindowsBuild, which downloads into the checkout.
  def initialize(sources, platform:, linux:, linux_build:, windows_build:, out: $stdout)
    @sources = sources
    @platform = platform
    @linux = linux
    @linux_build = linux_build
    @windows_build = windows_build
    @out = out
  end

  # Downloads into +checkout+: on Linux and macOS through +cache+, a
  # SourceCache that every checkout on the computer shares.
  def fetch(checkout, cache)
    return cache.share(paths) { |root| fetch_into(root) } unless @platform == "windows"

    fetch_into(checkout)
    @windows_build.fetch
  end

  # Each path that a fetch writes, relative to a root.
  private def paths = @sources.map(&:path) + (linux? ? [@linux] : [])

  private def fetch_into(root)
    @sources.each do |source|
      SourceArchive.new(source, root:, out: @out).fetch
      @out.puts "✅ #{source.path} is #{source.url}, SHA-256 #{source.sha256}"
    end
    @linux_build.call(root).fetch if linux?
  end

  private def linux? = @platform == "linux"
end
