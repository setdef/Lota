# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "forms"

# Lota takes each form of a call that LÖVE chooses by the types or the
# number of its arguments. What each form does is its own test's to check;
# a form that Lota lacks raises here.
class TakenFormsTest < Minitest::Test
  FILE = "forms.txt"

  def setup
    skip "Quarantined: it leaves the window and graphics changed for later tests (https://github.com/setdef/Lota/issues/69)"
    EngineHelper.open_window
    @was = EngineHelper.hide_deprecation_notices
    @identity = Lota::Filesystem.identity
    @vsync = Lota::Window.vsync
    Lota::Filesystem.identity = "lota-forms"
    Lota::Audio.set_effect("cave", type: :reverb)
  end

  # Minitest runs it after a skip too, and settle would change the graphics
  # state that later tests draw with.
  def teardown
    return if skipped?

    settle
    Lota::Audio.stop
    Lota::Audio.set_effect("cave", false)
    Lota::Filesystem.remove(FILE)
    Lota::Filesystem.identity = @identity
    Lota::Window.vsync = @vsync
    EngineHelper.show_deprecation_notices(@was)
  end

  # Puts back what a call may have set for those after it.
  def settle
    Lota::Graphics.reset
    Lota::Keyboard.text_input = false
    Lota::Event.clear
  end

  # Every call that raised, and what it raised.
  def test_each_form_is_taken
    things = Forms::Things.new
    refused = Forms::CALLS.flat_map do |love_name, forms|
      forms.flat_map do |test, calls|
        next [] if calls.is_a?(String)

        calls.each.with_index(1).filter_map do |call, index|
          things.instance_exec(&call)
          nil
        rescue => e
          "#{love_name}, #{test}, call #{index}: #{e.class}: #{e.message}"
        ensure
          settle
        end
      end
    end

    assert_empty refused
  end
end
