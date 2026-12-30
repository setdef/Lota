# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rubygems/package"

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
end
