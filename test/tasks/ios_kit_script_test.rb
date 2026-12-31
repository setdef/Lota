# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../ipad/icon"
require "open3"
require "rbconfig"

# The commands the iOS kit's workflow runs, each a Ruby of its own with no
# bundle (.github/workflows/ios-kit.yml).
class IosKitScriptTest < Minitest::Test
  include TreeHelper

  SCRIPT = File.join(ROOT, "ipad/prepare.rb")

  def prepare(env, *)
    Open3.capture2e(env, RbConfig.ruby, SCRIPT, *)
  end

  def test_layout_and_then_finish_make_the_project
    in_tree do |root|
      write(root, "game/main.rb")
      KitIcon.write(File.join(root, "game/icon.png"), 1024, 1024, "")
      env = {
"KIT_GAME_CLONE" => File.join(root, "game"),
"KIT_PROJECT" => File.join(root, "project"),
"KIT_JSON" => File.join(root, "kit.json"),
"KIT_LOTA_GEM" => ROOT,
"KIT_ICON" => "icon.png",
}

      output, status = prepare(env, "layout")
      assert status.success?, output
      output, status = prepare(env, "finish", File.join(root, "project"))
      assert status.success?, output

      assert_path_exists File.join(root, "project/game/game/main.rb")
      assert_path_exists File.join(root, "project/README.txt")
    end
  end

  def test_another_command_says_how_to_call_it
    output, status = prepare({}, "build")

    refute status.success?
    assert_includes output, "usage: ruby prepare.rb layout | finish PROJECT"
  end

  def test_the_simulator_runs_say_how_to_call_them
    output, status = Open3.capture2e(RbConfig.ruby, File.join(ROOT, "ipad/simulator.rb"))

    refute status.success?
    assert_includes output, "usage: simulator.rb"
  end
end
