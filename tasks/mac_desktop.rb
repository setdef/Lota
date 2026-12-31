# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "desktop_tests"

# The tests that take something from whoever is at a Mac: the pointer, the
# keyboard focus, the screen, or what they copied. On macOS the tests'
# windows open on the person's own desktop, behind the program they use, so
# the checks before a push, which run while the person works, leave these
# to CI, whose gate runs them all (rake test:at_once). Linux gives every
# test process a display of its own (tasks/headless.rb), so nothing is left
# out there, and WindowsDesktop names Windows'.
module MacDesktop
  extend DesktopTests

  GROUPS = [
    DesktopTests::Group.new(
      file: "test/lovetest/mouse_test.rb",
      tests: %w[
        MouseTest#test_get_position
        MouseTest#test_get_x
        MouseTest#test_get_y
        MouseTest#test_set_position
        MouseTest#test_set_x
        MouseTest#test_set_y
      ],
      reason: "they move the pointer, which SDL warps with CGWarpMouseCursorPosition (SDL 3.4.10, " \
        "src/video/cocoa/SDL_cocoamouse.m, Cocoa_WarpMouseGlobal), and read it back"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/mouse_test.rb",
      tests: %w[MouseTest#test_get_relative_mode MouseTest#test_set_relative_mode],
      reason: "relative mode stops the pointer following the mouse, with or without the focus " \
        "(SDL_cocoamouse.m, Cocoa_SetRelativeMouseMode)"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/mouse_test.rb",
      tests: %w[MouseTest#test_set_grabbed],
      reason: "it takes the keyboard focus (test/native/focus_for_tests.rb), and SDL then keeps the pointer in the window"
    ),
    DesktopTests::Group.new(
      file: "test/native/cursor_test.rb",
      tests: %w[Lota::CursorTest#test_the_global_position_is_the_pointer_on_its_display],
      reason: "it moves the pointer and reads where it is on the desktop"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/window_test.rb",
      tests: %w[WindowTest#test_is_occluded],
      reason: "it takes the keyboard focus (test/native/focus_for_tests.rb)"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/window_test.rb",
      tests: %w[WindowTest#test_get_fullscreen WindowTest#test_set_fullscreen],
      reason: "they fill the screen that the person works on"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/system_test.rb",
      tests: %w[SystemTest#test_get_clipboard_text SystemTest#test_set_clipboard_text],
      reason: "they replace what the person copied, and read it back"
    ),
    DesktopTests::Group.new(
      file: "test/native/error_handler_test.rb",
      tests: %w[
        Lota::ErrorHandlerTest#test_ctrl_c_copies_the_error_and_its_traceback
        Lota::ErrorHandlerTest#test_c_alone_copies_nothing
        Lota::ErrorHandlerTest#test_an_error_whose_text_is_not_utf8_is_shown_without_its_stray_bytes
      ],
      reason: "they replace what the person copied, and read it back"
    ),
    DesktopTests::Group.new(
      file: "test/native/lota_run_test.rb",
      tests: %w[LotaRunTest#test_lovetest_passes_when_run_by_lota_run],
      reason: "it runs all of Lövetest under the lota program, the tests above among them"
    ),
  ].freeze
end
