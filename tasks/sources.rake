# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "licensing"
require_relative "linux_build"
require_relative "windows_build"
require_relative "source_archive"
require_relative "source_cache"
require_relative "source_downloads"

namespace :sources do
  desc "Download the source archives the precompiled gem carries (ext/lota/licenses.rb) into vendor/sources, " \
    "and on Linux and Windows what LÖVE's dependencies build from"
  task :fetch do
    sources = Licensing.load("ext/lota/licenses.rb").frameworks.each_value.filter_map(&:source).uniq
    linux_build = lambda do |root|
      LinuxBuild.new(makefile: LINUX_BUILD.makefile, sources: File.join(root, LINUX_SOURCES), root: "tmp/dependencies")
    end
    # tasks/engine.rake has the platform, and its builds.
    SourceDownloads.new(sources, platform: ENGINE_PLATFORM, linux: LINUX_SOURCES, linux_build:, windows_build: WINDOWS_BUILD)
      .fetch(Dir.pwd, SourceCache.new(checkout: Dir.pwd, cache: SourceCache.folder(ENV)))
  rescue SourceArchive::Failure, LinuxBuild::Failure, WindowsBuild::Failure => e
    abort "❌ #{e.message}"
  end
end
