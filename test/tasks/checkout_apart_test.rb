# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/checkout_apart"

# CheckoutApart gives a check a checkout of HEAD that it may change, and
# leaves the one it was made from, and the LÖVE they share, as they were.
class CheckoutApartTest < Minitest::Test
  include TreeHelper

  def project(dir)
    write(dir, "lib/game.rb", "committed\n")
    run!(dir, "git", "init", "--quiet", "--initial-branch=trunk")
    run!(dir, "git", "add", "--all")
    run!(dir, "git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m", "first")
    write(dir, "vendor/love/version.h", "12.0\n")
  end

  def test_what_a_check_changes_there_stays_there
    in_tree do |dir|
      project(dir)
      seen = CheckoutApart.new(dir).open do |checkout, _environment|
        File.write(File.join(checkout, "lib/game.rb"), "changed\n")
        [checkout, File.read(File.join(checkout, "vendor/love/version.h"))]
      end

      assert_equal "12.0\n", seen.last
      refute_path_exists seen.first
      assert_equal "committed\n", File.read(File.join(dir, "lib/game.rb"))
      assert_equal "12.0\n", File.read(File.join(dir, "vendor/love/version.h"))
      assert_equal 1, run!(dir, "git", "worktree", "list").lines.size
    end
  end

  def test_a_check_that_raises_leaves_no_checkout_behind
    in_tree do |dir|
      project(dir)
      made = nil

      assert_raises(RuntimeError) do
        CheckoutApart.new(dir).open do |checkout, _environment|
          made = checkout
          raise "the check failed"
        end
      end
      refute_path_exists made
      assert_path_exists File.join(dir, "vendor/love/version.h")
    end
  end

  # This checkout's Gemfile puts its lib on the load path, where a program
  # there would find a file the check took away.
  def test_a_program_there_runs_without_this_checkouts_bundle
    in_tree do |dir|
      project(dir)

      CheckoutApart.new(dir).open do |_checkout, environment|
        assert_nil environment["BUNDLE_GEMFILE"]
        assert_equal File.join(dir, "vendor/bundle"), environment["BUNDLE_PATH"]
      end
    end
  end
end
