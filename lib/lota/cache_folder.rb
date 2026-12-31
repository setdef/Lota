# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The folder where Lota keeps what it, or a game, had to download, so
  # that later runs need no network: +lota+ in the developer's cache, the
  # one that the XDG Base Directory Specification names, on every system.
  module CacheFolder
    # The path of the folder +name+ there: in the XDG_CACHE_HOME of +env+,
    # or in <tt>.cache</tt> in the home folder.
    #
    # === Example
    #
    #   Lota::CacheFolder.of("fledge", {}) # => "/home/you/.cache/lota/fledge"
    def self.of(name, env = ENV.to_h)
      base = env["XDG_CACHE_HOME"].to_s
      base = File.join(Dir.home, ".cache") if base.empty?
      File.join(base, "lota", name)
    end
  end
  private_constant :CacheFolder
end
