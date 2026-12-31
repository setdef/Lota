# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "desktop_input_lock"
require "fileutils"
require_relative "test_home"

# Gives each process in which Poka-Yoke Mutation (rake mutation) runs tests
# a home and an X display that no other process running at the same time
# has, so that none removes another's saves or takes its window's focus,
# which would fail a test whatever the change to the code was.
#
# pym loads the tests once and forks most of its processes from there, so
# this runs as a process starts its first test, and not as a file loads. The
# engine reads both variables later than that: the home when a test opens
# its filesystem, and the display when one opens its window.
module MutationProcess
  # Where pym has the process's number, which no other process running at the
  # same time has.
  NUMBER = "PYM_WORKER"

  # Why pym leaves out a test that counts the objects Ruby makes.
  COUNTS_OBJECTS = "it counts the objects a call makes, and the code that pym switches its changes with makes more"

  # Why pym leaves out a test of the extension's C++ that takes seconds. Each
  # change to a constant runs through every test.
  CHECKS_CPP = "it checks when the extension's C++ lets go of a wrapper, which pym doesn't change, for seven seconds"

  # The tests that pym leaves out, "Class#test" each, with why. Whole files
  # are left out in .config/pym/config.kdl.
  LEAVES_OUT = {
    "Lota::CallbacksTest#test_a_redefined_callback_receives_what_its_new_definition_declares" => COUNTS_OBJECTS,
    "Lota::CallbacksTest#test_calling_a_callback_again_allocates_only_its_arguments_and_its_method" => COUNTS_OBJECTS,
    "Lota::JoystickEventsTest#test_joysticks_never_returns_a_wrapper_the_collector_found_dead" => CHECKS_CPP,
    "PhysicsBindingsTest#test_bodies_never_returns_a_wrapper_the_collector_found_dead" => CHECKS_CPP,
  }.freeze

  # What the process numbered +number+ changes in the environment +env+: a
  # home inside the run's, emptied of what an earlier process with that
  # number left, and its display of those LOTA_GATE_DISPLAYS lists, on
  # which it needs no desktop input lock but one of its own.
  def self.environment(number, env: ENV)
    home = File.join(env.fetch("LOTA_TEST_HOME"), "mutation-#{number}")
    FileUtils.rm_rf(home)
    FileUtils.mkdir_p(home)
    displays = env.fetch("LOTA_GATE_DISPLAYS", "").split
    display = displays.empty? ? {} : { "DISPLAY" => displays.fetch(Integer(number, 10)), "DESKTOP_INPUT_LOCK" => File.join(home, "desktop-input.lock") }
    [home, display]
  end

  # Moves this process into them, once.
  def self.enter(env: ENV)
    return if @entered || !env.key?(NUMBER)

    @entered = true
    home, display = environment(env.fetch(NUMBER), env:)
    env.update(display)
    TestHome.enter(home)
    lock = display["DESKTOP_INPUT_LOCK"]
    @input = DesktopInputLock.new(lock:, marker: "#{lock}.away") if lock
  end

  # The process's desktop input lock, or nil where the processes share the
  # desktop's. DesktopInputLock reads the environment as it loads, which was
  # before pym forked this process.
  def self.input = @input

  # Has a test that asks for the desktop's lock take the process's.
  module OwnInput
    def acquire(speak: true) = MutationProcess.input&.acquire(speak:) || super
  end

  # Runs before each test's setup, and before LeftState reads what the test
  # may not change.
  module Enter
    def before_setup
      MutationProcess.enter
      super
    end
  end

  # The names of a class's tests, less those that pym leaves out.
  module Choose
    def runnable_methods = super.reject { |test| LEAVES_OUT.key?("#{self}##{test}") }
  end

  # Has the tests that load after this run as pym needs them to.
  def self.install
    Minitest::Test.singleton_class.prepend(Choose)
    Minitest::Test.prepend(Enter)
    DesktopInputLock.singleton_class.prepend(OwnInput)
  end
end
