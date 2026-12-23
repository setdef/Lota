# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../ipad/prepare"
require "yaml"

# The iOS kit's settings (.github/workflows/ios-kit.yml and
# ipad/prepare.rb) that change what an app does. The app is built and
# checked against them only on a Mac (ipad/check_app.rb).
class IosKitTest < Minitest::Test
  include TreeHelper

  HIDING = %r{<key>UIStatusBarHidden</key>\s*<true/>\s*<key>UIViewControllerBasedStatusBarAppearance</key>\s*<false/>}

  def kit_plist(hide_status_bar:)
    file = File.join(ROOT, "ext/lota/phone/host/ios/Host/Info.plist")
    KitPrepare.kit_plist(File.read(file), file, hide_status_bar:, audio: "ambient",
      iphone: %w[UIInterfaceOrientationPortrait], ipad: %w[UIInterfaceOrientationPortrait])
      .gsub(/<!--.*?-->/m, "")
  end

  def test_a_developer_can_have_the_app_hide_the_status_bar
    assert_match HIDING, kit_plist(hide_status_bar: true)
  end

  def test_the_app_leaves_the_status_bar_to_the_window_otherwise
    refute_includes kit_plist(hide_status_bar: false), "StatusBar"
  end

  # +true+ is how YAML 1.1, which Psych reads, loads the workflow's +on+.
  def test_the_workflow_hides_the_status_bar_only_when_asked
    events = YAML.safe_load_file(File.join(ROOT, ".github/workflows/ios-kit.yml")).fetch(true)

    %w[workflow_dispatch workflow_call].each do |event|
      assert_equal false, events.fetch(event).fetch("inputs").fetch("hide_status_bar").fetch("default"), event
    end
  end
end
