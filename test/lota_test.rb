# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "engine_helper"
require_relative "replaced_method"
require "lota/app"
require "lota/fuser/screen"

# lota is always there, and each module has a lowercase accessor, so a
# tutorial's love. becomes lota. and nothing else changes
# (doc/contributors/design/game.md). An accessor returns its module once the
# module is open, so the tests that read them open the engine first. That a
# module the settings turn off is nil is test/native/lota_run_test.rb's to
# prove, in a process of its own.
class LotaTest < Minitest::Test
  include ReplacedMethod

  def test_lota_returns_lota_from_anywhere
    assert_same Lota, lota
    assert_same Lota, Object.new.instance_eval { lota }
  end

  def test_lota_is_private
    refute_respond_to Object.new, :lota
    assert_includes Kernel.private_instance_methods, :lota
  end

  def test_each_module_has_a_lowercase_accessor
    EngineHelper.open_window
    modules = {
      filesystem: Lota::Filesystem,
      image: Lota::Image,
      graphics: Lota::Graphics,
      timer: Lota::Timer,
      event: Lota::Event,
      window: Lota::Window,
      joystick: Lota::Joystick,
      keyboard: Lota::Keyboard,
      touch: Lota::Touch,
      font: Lota::Font,
      system: Lota::System,
      sensor: Lota::Sensor,
      video: Lota::Video,
      physics: Lota::Physics,
      data: Lota::Data,
    }

    modules.each { |name, mod| assert_same mod, lota.public_send(name), name }
  end

  # Every module Lota translates from LÖVE has an accessor. What a game can
  # reach beside them isn't a LÖVE module.
  # Lota::Data is both LÖVE's root type Data and love.data's module
  # (doc/contributors/design/translation.md), so it has one.
  def test_no_module_lacks_an_accessor
    EngineHelper.open_window
    own = %w[
      Lota::DefaultCallbacks
      Lota::Object
      Lota::Record
      Lota::Info
    ]
    own.each { |name| assert Object.const_defined?(name), "#{name}, listed as Lota's own, is not defined" }
    modules = Lota.constants.map { |name| Lota.const_get(name) }.grep(Module)
    modules.reject! { |mod| mod.is_a?(Class) || own.include?(mod.name) }

    modules.each do |mod|
      accessor = mod.name.split("::").last.downcase

      assert_same mod, Lota.public_send(accessor), accessor
    end
  end

  # Those a game may rely on, and the internals it can still reach (#77).
  # Every program of Lota's is loaded here, and none adds to them.
  def test_a_game_reaches_only_these_of_lotas_constants
    lib = File.expand_path("../lib/lota", __dir__)
    reached = Lota.constants.select do |name|
      file = Lota.const_source_location(name).first
      file.nil? || file.start_with?(lib)
    end

    assert_equal %i[
      Audio
      Boot
      Data
      DefaultCallbacks
      Event
      Filesystem
      Font
      Graphics
      Image
      Info
      Joystick
      Keyboard
      Math
      Mouse
      Object
      Physics
      Record
      Sensor
      Settings
      Sound
      System
      Thread
      Timer
      Touch
      VERSION
      Video
      Window
    ], reached.sort
  end

  # An entry script starts a game with these two, and Lota's own programs ask
  # Lota::BootSequence for the rest.
  def test_an_entry_script_makes_a_boot_and_calls_it
    assert_empty Lota::Boot.singleton_methods(false)
    assert_equal %i[call], Lota::Boot.public_instance_methods(false)
  end

  def test_a_callback_defined_through_lota_is_a_method_on_lota
    def lota.lota_test_callback(value) = value * 2

    assert_equal 4, Lota.lota_test_callback(2)
  ensure
    Lota.singleton_class.remove_method(:lota_test_callback)
  end

  def test_windows_loads_lotas_dlls_before_its_extension_and_no_other_system_does
    loaded = []
    replacing(Lota, :require, -> (feature) { loaded << feature }) do
      Lota.__send__(:preload, "x86_64-linux")
      Lota.__send__(:preload, "x64-mingw-ucrt")
    end

    assert_equal ["lota/preload"], loaded
  end
end
