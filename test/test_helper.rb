# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# rake test:native puts the sanitized extensions ahead of lib on the load
# path; moving lib to the front would load lib/lota's bundle instead.
lib = File.expand_path("../lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)

require "fileutils"
require "minitest"
require "tmpdir"
require_relative "coverage_recorder"
require_relative "left_state"
require_relative "test_audio"
require_relative "test_home"

# Every test, and every program a test starts, gets a home of its own
# before the engine loads (test/test_home.rb), so a test that saves never
# touches yours. OpenAL Soft plays into a wave file in that home, so no
# test makes a sound, and records nowhere but on a GitHub runner on Linux
# (test/test_audio.rb).
unless ENV["LOTA_TEST_HOME"]
  home = Dir.mktmpdir("lota-test-home-")
  TestHome.enter(home)
  Minitest.after_run { FileUtils.rm_rf(home) }
end
TestAudio.set_up

# The windows the tests open, here and in every program they start, the
# parity harness's LÖVE among them, stay in the background, so they take
# no keyboard focus from whatever the person at the computer is typing in.
# SDL reads its hints from the environment: SDL_MAC_BACKGROUND_APP keeps
# it from making the program a regular one and activating it as it starts
# (SDL 3.4.10, src/video/cocoa/SDL_cocoaevents.m, Cocoa_RegisterApp and
# applicationDidFinishLaunching), and SDL_WINDOW_ACTIVATE_WHEN_SHOWN and
# SDL_WINDOW_ACTIVATE_WHEN_RAISED keep showing a window and raising it,
# which LÖVE does on every setMode (window/sdl/Window.cpp:644), from
# activating it (src/video/cocoa/SDL_cocoawindow.m, Cocoa_ShowWindow and
# Cocoa_RaiseWindow). A game a player runs gets none of them. Dialogs
# activate their program regardless, so the harness that presses Return
# on them also keeps it in the background (ext/lota/native_test/dialogs.mm).
# On Linux, under X11, only the last does anything: SDL leaves whether a
# window takes focus as it is shown to the window manager
# (src/video/x11/SDL_x11window.c, X11_ShowWindow), so CI runs the tests
# on a display of their own, Xvfb's, as LÖVE's own Linux CI runs Lövetest
# (vendor/love/.github/workflows/main.yml).
ENV.update("SDL_MAC_BACKGROUND_APP" => "1", "SDL_WINDOW_ACTIVATE_WHEN_SHOWN" => "0",
  "SDL_WINDOW_ACTIVATE_WHEN_RAISED" => "0")

# Lota loads the engine, which rake test:unit's tests never touch
# (test/unit_guard.rb). It loads ahead of Minitest, so the exit procs it
# registers run after the tests do.
require "lota" unless defined?(UnitGuard) && UnitGuard.installed?

# The dialogs nobody can answer are refused in this process, on macOS and
# Windows, and in each Ruby a test starts (test/dialog_guard.rb).
require_relative "dialog_guard" unless defined?(UnitGuard) && UnitGuard.installed?

require "minitest/autorun"

# Names the program after the test it runs, which Ruby writes in its report
# of a crash as the loaded script. A crash on a thread that runs no Ruby,
# such as one of LÖVE's, has no Ruby backtrace to name the test.
module ProgramNamedForTest
  def run
    $PROGRAM_NAME = "#{self.class}##{name}"
    super
  end
end
Minitest::Test.prepend(ProgramNamedForTest)

# Under rake mutation, each process has a home and a display to itself, and
# leaves out the tests that can't judge a change there. LeftState stays out,
# since it reads some of Lota's settings around every test: each change to
# those methods would run through every test, and one it failed would count
# as caught with no test that checks the method.
if ENV.key?("LOTA_MUTATION")
  require_relative "mutation_process"
  MutationProcess.install
else
  # Fails a test that leaves the window, the environment, or anything else
  # that the tests of this process share other than it found it.
  LeftState.share
  Minitest::Test.prepend(LeftState::Check)
end
