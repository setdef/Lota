# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Runs commands outside the bundle that rake runs in, since a Ruby started
# under that bundle finds no gem but those in Lota's Gemfile. The Windows
# checks run without Bundler, so there the commands are outside one already.
class OutsideBundle
  # The Bundler among the constants of +names+, or nil where this process
  # hasn't loaded it.
  def self.bundler(names = Object)
    names.const_get(:Bundler) if names.const_defined?(:Bundler, false)
  end

  # [bundler] Bundler, or nil.
  def initialize(bundler: self.class.bundler)
    @bundler = bundler
  end

  # Runs the block, whose commands start outside any bundle, and returns
  # what it returns.
  def run(&) = @bundler ? @bundler.with_unbundled_env(&) : yield
end
