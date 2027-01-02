# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/gem_command"

# How the tasks, the workflows, and the scripts run RubyGems. Outfit's
# Ruby on Windows, which Lota's Windows jobs run, has no script named gem,
# only gem.cmd, so ruby -S gem finds it only where another Ruby's gem is on
# the PATH, and then runs that one.
class GemCommandTest < Minitest::Test
  include TreeHelper

  # The files that start RubyGems.
  STARTERS = "{.github,.githooks,bin,tasks}/**/{*,.*}"

  # Nothing on the PATH, and no bundle, as a tool run outside one has.
  ALONE = { "PATH" => "", "RUBYOPT" => CoverageRecorder.rubyopt(nil), "BUNDLE_GEMFILE" => nil }.freeze

  def test_it_runs_the_rubygems_of_the_ruby_that_runs_it_with_nothing_on_the_path
    output, status = Open3.capture2e(ALONE, *GemCommand.command("--version"), chdir: ROOT)

    assert_predicate status, :success?, output
    assert_equal "#{Gem::VERSION}\n", output
  end

  def test_a_failing_gem_command_fails
    _, status = Open3.capture2e(ALONE, *GemCommand.command("no-such-command"))

    refute_predicate status, :success?
  end

  def test_nothing_looks_for_a_script_named_gem_on_the_path
    found = Dir.glob(STARTERS, base: ROOT).select { |path| File.file?(File.join(ROOT, path)) }
      .select { |path| File.read(File.join(ROOT, path)).scrub.match?(/-S["', ]+gem\b/) }

    assert_empty found, "run RubyGems as tasks/gem_command.rb"
  end
end
