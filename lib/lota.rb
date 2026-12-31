# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "lota/version"

module Lota
end

# The engine's error messages name LÖVE's Lua API, so the extension hands
# each to Lota::ErrorMessage as Ruby raises it
# (doc/contributors/design/translation.md).
require_relative "lota/restart"
require_relative "lota/error_message"

module Lota
  # Windows has no rpath, and finds a DLL by its name in directories the
  # process chooses, so the extension's DLLs are loaded first, each by its
  # absolute path, from lib/lota/libraries (ext/lota/preload).
  private_class_method def self.preload(platform)
    require "lota/preload" if platform.include?("mingw")
  end
  preload(RUBY_PLATFORM)
end
require "lota/native"

module Lota
  private_constant :Native

  # Ruby runs exit procs on the main thread, after the game and before it
  # frees what is left. Releases the collector queued on other threads happen
  # here, so none is lost (doc/contributors/design/engine.md); Ruby itself then
  # frees the remaining wrappers on the main thread.
  at_exit { Native.drain_release_queue }
end

require_relative "lota/enum_name"
require_relative "lota/lua"
require_relative "lota/argument_count"
require_relative "lota/list_argument"
require_relative "lota/object"
require_relative "lota/record"
require_relative "lota/deprecation"
require_relative "lota/data"
require_relative "lota/filesystem"
require_relative "lota/image"
require_relative "lota/font"
require_relative "lota/graphics"
require_relative "lota/timer"
require_relative "lota/thread"
require_relative "lota/keyboard"
require_relative "lota/joystick"
require_relative "lota/mouse"
require_relative "lota/touch"
require_relative "lota/sensor"
require_relative "lota/sound"
require_relative "lota/audio"
require_relative "lota/video"
require_relative "lota/math"
require_relative "lota/physics"
require_relative "lota/system"
require_relative "lota/event"
require_relative "lota/window"
require_relative "lota/engine_classes"
require_relative "lota/settings"
require_relative "lota/callbacks"
require_relative "lota/default_callbacks"
require_relative "lota/info"
require_relative "lota/archive"
require_relative "lota/no_game"
require_relative "lota/arg"
require_relative "lota/load_check"
require_relative "lota/boot"

module Lota
  def self.restart
    Restart.__send__(:value)
  end

  def self.filesystem
    Filesystem
  end

  def self.image
    Image if Native::Image.open?
  end

  def self.font
    Font if Native::Font.open?
  end

  def self.graphics
    Graphics if Ractor.main? && Native::Graphics.open?
  end

  def self.data
    Data if Native::Data.open?
  end

  def self.timer
    Timer if Native::Timer.open?
  end

  def self.thread
    Thread if Native::Thread.open?
  end

  def self.event
    Event if Native::Event.open?
  end

  def self.keyboard
    Keyboard if Native::Keyboard.open?
  end

  def self.joystick
    Joystick if Native::Joystick.open?
  end

  def self.mouse
    Mouse if Native::Mouse.open?
  end

  def self.touch
    Touch if Native::Touch.open?
  end

  def self.sensor
    Sensor if Native::Sensor.open?
  end

  def self.video
    Video if Native::Video.open?
  end

  def self.sound
    Sound if Native::Sound.open?
  end

  def self.audio
    Audio if Native::Audio.open?
  end

  def self.physics
    Physics if Native::Physics.open?
  end

  def self.math
    Math if Native::Math.open?
  end

  def self.system
    System if Native::System.open?
  end

  def self.window
    Window if Ractor.main? && Native::Window.open?
  end
end

module Kernel
  # Lota, from anywhere, as LÖVE's love table is everywhere in a LÖVE
  # game (doc/contributors/design/game.md).
  #
  # It is private, as +puts+ and +require+ are, so it adds no method to
  # any object's public interface.
  #
  # === Examples
  #
  #   def lota.update(dt)
  #     @x += 100 * dt
  #   end
  #
  #   lota.graphics.clear(0, 0, 0)
  private def lota
    Lota
  end
end
