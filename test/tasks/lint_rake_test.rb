# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/crosslint_build"
require "rake"

# The tasks of tasks/lint.rake, in a Rake application of the test's own, with
# what they would run recorded in place of running it.
class LintRakeTest < Minitest::Test
  MAIN = TOPLEVEL_BINDING.receiver

  # Loaded once: Ruby counts the coverage of a file's last load alone.
  def self.tasks
    @tasks ||= Rake::Application.new.tap do |application|
      previous = Rake.application
      Rake.application = application
      load File.expand_path("../../tasks/lint.rake", __dir__)
    ensure
      Rake.application = previous
    end
  end

  def setup
    ran = @ran = []
    MAIN.define_singleton_method(:sh) { |*command| ran << command }
    @missing = CrossLintBuild.method(:missing)
  end

  def teardown
    CrossLintBuild.define_singleton_method(:missing, @missing)
    MAIN.singleton_class.remove_method(:sh)
  end

  def crosslint(missing:)
    CrossLintBuild.define_singleton_method(:missing) { missing }
    task = self.class.tasks["lint:crosslint"]
    task.reenable
    capture_io { task.invoke }.first
  end

  def test_crosslint_checks_the_project_where_it_has_a_build
    crosslint(missing: nil)

    assert_equal [%w[crosslint check]], @ran
  end

  def test_crosslint_says_why_it_checks_nothing_where_it_has_none
    out = crosslint(missing: "CrossLint has no build here")

    assert_equal "lint:crosslint: CrossLint has no build here; CI checks it\n", out
    assert_empty @ran
  end
end
