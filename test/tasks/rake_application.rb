# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require "rake"

# The repository's Rake application, for tests of its tasks: each runs with
# it as Rake's current one.
module RakeApplication
  # The Rakefile defines constants, so it loads once per process. Its
  # tasks land in whichever application is current as it loads, and Rake
  # changes into the Rakefile's directory.
  def self.application
    @application ||= Rake::Application.new.tap do |application|
      Rake.application = application
      application.init("rake", ["--rakefile", File.expand_path("../../Rakefile", __dir__)])
      application.load_rakefile
    end
  end

  def setup
    @previous = Rake.application
    Rake.application = RakeApplication.application
  end

  def teardown
    Rake.application = @previous
  end
end
