# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

namespace :package do
  desc "Build the gem that developers install, Lota's app with its Ruby in it, into OUT (dist/gem), shipping the library " \
    "gem LIBRARY (rake package:native), or the one RubyGems installed for this platform"
  task :app, %i[library out] do |_task, arguments|
    require "lota"
    require_relative "lota_gem"
    library = arguments[:library]
    puts "✅ Built #{LotaGem.new(library && File.expand_path(library), arguments[:out] || 'dist/gem').call}"
  rescue Lota::Fuse::Error => e
    abort "rake package:app: #{e.message}"
  end
end
