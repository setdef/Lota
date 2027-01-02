# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "reference_love"
require_relative "reference_lovetest"

# The love executable the parity harness compares Lota with
# (tasks/reference_love.rb), built from vendor/love as LÖVE's own macOS CI
# builds it; on Linux, as its Linux CI builds it (tasks/linux_build.rb).
REFERENCE_LOVE = ReferenceLove.new(love: "vendor/love", dependencies: "vendor/love-apple-dependencies",
  root: "tmp/reference")

# Builds the reference love for +platform+, and answers its path. On Linux,
# love-appimage-source's Makefile builds it beside the dependencies it links
# (tasks/engine.rake, tasks/linux_build.rb).
def build_reference_love(platform = ENGINE_PLATFORM)
  (platform == "linux") ? LINUX_BUILD.love("vendor/love") : REFERENCE_LOVE.build
end

namespace :reference do
  desc "Build the reference love from vendor/love, as LÖVE's macOS CI does into tmp/reference, " \
    "or its Linux CI into tmp/dependencies"
  task :love do
    ENV["LOTA_REFERENCE_LOVE"] = build_reference_love
  rescue ReferenceLove::Failure, LinuxBuild::Failure => e
    abort "❌ #{e.message}"
  end

  desc "Run Lövetest, LÖVE's own test suite, in the reference love, and fail if a test does"
  task lovetest: :love do
    ReferenceLovetest.new(love: ENV.fetch("LOTA_REFERENCE_LOVE"), testing: "vendor/love/testing",
      root: "tmp/reference-lovetest").run
  rescue ReferenceLovetest::Failure => e
    abort "❌ #{e.message}"
  end
end
