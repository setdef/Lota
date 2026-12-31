# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "desktop_tests"

# The tests of the Windows checks (.github/windows_checks.rb tests) that
# need the visible desktop to themselves: each moves Windows' pointer,
# confines it, takes the keyboard focus or activates a window, writes the
# clipboard, or asks which window is in front, and reads back what it
# did. The pointer, the focus, and the clipboard are the desktop's, not
# the test's, so another program on the same desktop doing the same
# between the two fails the test, and the test does the same to that
# program. The desktop input lock (the desktop_input_lock gem,
# test/native/focus_for_tests.rb) keeps Lota's own checks from doing so
# to each other, but not the programs of other projects. On a desktop of
# the run's own that is not on the screen, Windows refuses the calls they
# make outright: SendInput, Get- and SetCursorPos, and
# SetForegroundWindow fail, and GetForegroundWindow answers no window. So
# the checks before a push, which may share the desktop or have one that
# is not on the screen, leave these out (--shared), and a session on the
# visible desktop, with nothing else using its keyboard, mouse, or focus,
# runs exactly them (--desktop). CI's runners are a job's alone, and run
# both.
#
# Every other test the Windows checks run makes none of those calls: it
# pushes its key, mouse, and touch events into SDL's queue
# (ext/lota/native_test/native_test.cpp, push), writes SDL's own keyboard
# state (hold), and reads its frames back from OpenGL, not the screen.
# The tests that move, maximize, minimize, restore, or fill the screen
# with their window (test/lovetest/tests/window.rb) do so with
# SetWindowPos and ShowWindow alone (SDL 3.4.10,
# src/video/windows/SDL_windowswindow.c, WIN_SetWindowPosition,
# WIN_MaximizeWindow, WIN_MinimizeWindow, WIN_RestoreWindow, and
# WIN_SetWindowFullscreen), and read back what SDL heard of the window's
# size and state, which a desktop of the run's own gives them as the
# visible one does.
module WindowsDesktop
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
      reason: "they move Windows' pointer, which SDL warps with SetCursorPos (SDL 3.4.10, " \
        "src/video/windows/SDL_windowsmouse.c, WIN_WarpMouse), and read it back"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/mouse_test.rb",
      tests: %w[MouseTest#test_set_grabbed],
      reason: "it takes the keyboard focus (test/native/focus_for_tests.rb), pressing Escape and Alt " \
        "with SendInput where Windows refuses (dialogs_windows.cpp, activate), and SDL then confines " \
        "the pointer to the window with ClipCursor (SDL_windowswindow.c, WIN_UpdateClipCursor)"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/mouse_test.rb",
      tests: %w[MouseTest#test_get_relative_mode MouseTest#test_set_relative_mode],
      reason: "relative mode confines the pointer with ClipCursor whenever the window has the focus " \
        "(WIN_UpdateClipCursor), which Windows may give it when the window in front closes"
    ),
    DesktopTests::Group.new(
      file: "test/native/cursor_test.rb",
      tests: %w[Lota::CursorTest#test_the_global_position_is_the_pointer_on_its_display],
      reason: "it moves Windows' pointer and reads where it is on the desktop"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/window_test.rb",
      tests: %w[WindowTest#test_is_occluded],
      reason: "it takes the keyboard focus (focus_for_tests.rb) and raises the window with " \
        "SetForegroundWindow (SDL_windowswindow.c, WIN_RaiseWindow)"
    ),
    DesktopTests::Group.new(
      file: "test/lovetest/system_test.rb",
      tests: %w[SystemTest#test_get_clipboard_text SystemTest#test_set_clipboard_text],
      reason: "they write the clipboard, which every desktop of the window station shares, and read it back"
    ),
    DesktopTests::Group.new(
      file: "test/native/error_handler_test.rb",
      tests: %w[
        Lota::ErrorHandlerTest#test_ctrl_c_copies_the_error_and_its_traceback
        Lota::ErrorHandlerTest#test_c_alone_copies_nothing
        Lota::ErrorHandlerTest#test_an_error_whose_text_is_not_utf8_is_shown_without_its_stray_bytes
      ],
      reason: "they write the clipboard, which every desktop of the window station shares, and read it back"
    ),
    DesktopTests::Group.new(
      file: "test/native/lota_run_test.rb",
      tests: %w[LotaRunTest#test_lovetest_passes_when_run_by_lota_run],
      reason: "it runs all of Lövetest under the lota program, the tests above among them"
    ),
    DesktopTests::Group.new(
      file: "test/native/window_state_test.rb",
      tests: %w[WindowStateTest#test_it_describes_sdls_window_as_macos_sees_it],
      reason: "it asks which window is in front, with GetForegroundWindow " \
        "(ext/lota/native_test/dialogs_windows.cpp, window_state), which a desktop not on the screen answers with none"
    ),
  ].freeze
end
