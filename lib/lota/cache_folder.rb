# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The folder where Lota keeps what a developer's computer downloaded
  # (sig/lota/cache_folder.rbs).
  module CacheFolder
    def self.of(name, env = ENV.to_h)
      base = env["XDG_CACHE_HOME"].to_s
      base = File.join(Dir.home, ".cache") if base.empty?
      File.join(base, "lota", name)
    end
  end
end
