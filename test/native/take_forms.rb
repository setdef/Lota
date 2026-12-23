# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Run by test/native/forms_test.rb in a Ruby of its own: makes every call in
# Forms::CALLS, and fails with each that raised, and what it raised. The calls
# change settings of the window, the graphics, and other modules, and load
# gamepad mappings, which LÖVE has no function to unload, so the process ends
# after them rather than go on to other tests.
require "lota"
require "lota_native_test"
require_relative "../engine_helper"
require_relative "forms"

# Puts back what a call may have set for those after it.
def settle
  Lota::Graphics.reset
  Lota::Keyboard.text_input = false
  Lota::Event.clear
end

EngineHelper.open_window
Lota::Audio.set_effect("cave", type: :reverb)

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

abort refused.join("\n") unless refused.empty?
