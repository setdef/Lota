# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbconfig/sizeof"

module Lota
  module App
    # What the Ruby that runs this file is, and where its gems are.
    #
    # ShellRuby has the developer's Ruby run this file on its own, so it
    # requires nothing of Lota's, and an older Ruby can read it.
    module RubyBuild
      # The first line of a report.
      HEADING = "Lota's report of a Ruby"

      # What a C extension is compiled against, on one line. An extension
      # compiled for a Ruby loads in another only when the two lines are the
      # same: a Ruby 4.1 of someone else's can have the ABI of Outfit's, and
      # lengths of 32 bits where Outfit's has 64 on Windows, and then an
      # extension of the one crashes the other. +config+ is what the Ruby
      # was built with.
      def self.facts(config = RbConfig::CONFIG)
        build = config.values_at("arch", "LIBRUBY_RELATIVE")
        [RUBY_ENGINE, Gem.extension_api_version, *build, RbConfig::SIZEOF["rb_len_t"]].join(" ")
      end

      # The lines that ShellRuby reads: the heading, the Ruby's description,
      # the facts, the folder that a gem is installed in, and each folder
      # that gems are found in.
      def self.report
        [HEADING, RUBY_DESCRIPTION, facts, Gem.dir, *Gem.path]
      end
    end
  end
end
