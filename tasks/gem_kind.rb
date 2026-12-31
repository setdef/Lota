# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rubygems/package"
require "tmpdir"

# Tells Lota's two kinds of gem for a platform apart, which have one name,
# version, and platform, and so one file name: the library gem, which
# NativeGem builds, and the gem of the app that ships it, which LotaGem
# builds and developers install (doc/contributors/design/packaging.md, "One
# name, two gems").
module GemKind
  # What the launcher of an app that Fledge built reads, where Fledge puts
  # the app in the app's gem. A library gem has no such file.
  APP_FILE = "libexec/fledge.cfg"

  # Whether the gem at +path+ holds Lota's app.
  def self.app?(path)
    Gem::Package.new(path).spec.files.include?(APP_FILE)
  end

  # The bytes of the library gem in the app's gem at +path+, or nil when it
  # holds none of the same name, version, and platform. Fledge keeps the file
  # of each gem that an app ships in the cache folder of the app's gems, which
  # on Windows is a folder deeper than elsewhere.
  def self.library(path)
    package = Gem::Package.new(path)
    Dir.mktmpdir("lota-gem-kind") do |folder|
      package.extract_files(folder, "libexec/*/cache/#{package.spec.file_name}")
      found = Dir.glob("**/*.gem", base: folder).first
      File.binread(File.join(folder, found)) if found
    end
  end
end
