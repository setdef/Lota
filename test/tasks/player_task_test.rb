# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "rake_file"
require_relative "../test_helper"
require_relative "../../tasks/player_app"

# The task of tasks/player.rake, with a stand-in for the app's build.
class PlayerTaskTest < Minitest::Test
  include RakeFile

  rake_file "tasks/player.rake"

  # Runs the block while the app's build notes what it is given, and raises
  # +failure+ as it runs. The task loads Lota, which a unit test can't.
  def building(failure: nil, &)
    asked = @asked = []
    app = Object.new
    app.define_singleton_method(:call) { failure ? raise(failure) : asked << :built }
    replacing(RakeFile::MAIN, :require, -> (feature) { asked << feature }) do
      replacing(PlayerApp, :new, -> (gem, out) { asked << gem << out; app }, &)
    end
  end

  def test_it_ships_the_gem_it_is_given_in_the_folder_it_is_given
    building { run_task("player", "pkg/lota.gem", "out") }

    assert_equal ["lota", File.expand_path("pkg/lota.gem"), "out", :built], @asked
  end

  def test_it_ships_the_installed_gem_into_dist_unless_it_is_given_others
    building { run_task("player") }

    assert_equal ["lota", nil, "dist/player", :built], @asked
  end

  def test_it_says_why_it_could_not_build_the_app
    building(failure: PlayerApp::Error.new("why")) { assert_equal "rake player: why\n", abort_of("player") }
  end
end
