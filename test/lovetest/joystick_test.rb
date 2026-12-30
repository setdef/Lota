# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Runs Lövetest's love.joystick tests, translated in tests/joystick.rb, in
# the test suite's own process. test/native/lota_run_test.rb runs them
# again through the lota program. Here, those that map a gamepad each run in
# a process of their own, since LÖVE has no way to take away a mapping.
require_relative "../test_helper"
require_relative "../own_process"
require_relative "tests/joystick"

JoystickTest.prepend(OwnProcess.of(__FILE__, :test_load_gamepad_mappings, :test_save_gamepad_mappings,
  :test_set_gamepad_mapping))
