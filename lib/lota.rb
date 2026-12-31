# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "lota/version"

# Make 2D games in Ruby.
#
# Lota is an independent project, not made, endorsed, or supported by the
# LÖVE Development Team.
#
# LÖVE is a mature 2D game engine with a decade of tutorials behind it. Its
# games are written in Lua, so a Rubyist who wants that engine has to
# leave Ruby to use it, and a Lua tutorial teaches them nothing about their
# own language.
#
# Lota builds a modified version of LÖVE's C++ engine and hands control to
# Ruby instead of Lua. The modules keep LÖVE's names, so a LÖVE tutorial
# still reads true: love.graphics becomes Lota::Graphics, love.audio
# becomes Lota::Audio, and newSpriteBatch becomes SpriteBatch.new.
#
# Lota::Native is the engine itself: LÖVE's C++ classes, bound to Ruby by
# a compiled extension (ext/lota).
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
require_relative "lota/boot"

# The lowercase spelling of each module, so that a LÖVE tutorial's
# love.graphics becomes lota.graphics and nothing else changes
# (doc/contributors/design/game.md). Lota::Graphics remains the idiomatic
# spelling.
#
# Each accessor returns +nil+ until its module is open, and for good when
# the settings turn the module off (<tt>t.modules.timer = false</tt>), as
# love.timer is nil until boot.lua requires it and stays nil when it does
# not (vendor/love/src/modules/love/boot.lua:347-372). So
# <tt>if lota.timer</tt> asks what LÖVE's <tt>if love.timer then</tt>
# asks. The constant stays defined, as LÖVE keeps the module's code: only
# the accessor tells whether the module was loaded. love.filesystem and
# love.system are always loaded (boot.lua:44-49), and so are
# Lota.filesystem and, once the lota program boots, Lota.system.
module Lota
  # The value the game was restarted with, or +nil+ on a normal start,
  # translated from love.restart (vendor/love/src/love.cpp, runlove,
  # lines 247-250).
  #
  # A game asks to start again with Lota::Event.restart. The +lota+
  # program ends it, and starts it again with the first argument that followed
  # <tt>"restart"</tt>, which this returns: +nil+, +true+, +false+, a
  # Float, a String, a Fiddle::Pointer, or a table, an Array or a Hash. A Symbol arrives as
  # the String of its name, an Integer as a Float, and a table as
  # Lota::Event.poll gives one back, an Array when its keys are 1 to n and
  # a Hash with String keys for Symbols otherwise, as the event queue
  # makes them. It is set before conf.rb loads, and the same in every
  # callback.
  #
  # On iOS a game that quits starts again too, and this returns the quit's
  # second value (Lota::Boot#call).
  #
  # === Example
  #
  #   def Lota.load
  #     @level = Lota.restart || "first"
  #   end
  #
  #   def Lota.keypressed(key)
  #     Lota::Event.restart("second") if key == :r
  #   end
  def self.restart
    Restart.__send__(:value)
  end

  # Lota::Filesystem, as love.filesystem.
  #
  # === Example
  #
  #   lota.filesystem # => Lota::Filesystem
  def self.filesystem
    Filesystem
  end

  # Lota::Image, as love.image, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.image # => Lota::Image
  def self.image
    Image if Native::Image.open?
  end

  # Lota::Font, as love.font, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.font # => Lota::Font
  def self.font
    Font if Native::Font.open?
  end

  # Lota::Graphics, as love.graphics, or +nil+ when the module is not open,
  # and in a thread's code (Lota::Thread), as love.graphics is in a LÖVE
  # thread, which LÖVE keeps it from loading (src/modules/thread/
  # LuaThread.cpp:71-73).
  #
  # === Example
  #
  #   lota.graphics.clear(0, 0, 0)
  def self.graphics
    Graphics if Ractor.main? && Native::Graphics.open?
  end

  # Lota::Data, as love.data, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.data # => Lota::Data
  def self.data
    Data if Native::Data.open?
  end

  # Lota::Timer, as love.timer, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   dt = lota.timer.step
  def self.timer
    Timer if Native::Timer.open?
  end

  # Lota::Thread, as love.thread, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.thread.channel("results")
  def self.thread
    Thread if Native::Thread.open?
  end

  # Lota::Event, as love.event, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.event.quit
  def self.event
    Event if Native::Event.open?
  end

  # Lota::Keyboard, as love.keyboard, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.keyboard.down?(:space)
  def self.keyboard
    Keyboard if Native::Keyboard.open?
  end

  # Lota::Joystick, as love.joystick, or +nil+ when the module is not
  # open.
  #
  # === Example
  #
  #   lota.joystick.joysticks
  def self.joystick
    Joystick if Native::Joystick.open?
  end

  # Lota::Mouse, as love.mouse, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.mouse.x
  def self.mouse
    Mouse if Native::Mouse.open?
  end

  # Lota::Touch, as love.touch, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.touch.touches
  def self.touch
    Touch if Native::Touch.open?
  end

  # Lota::Sensor, as love.sensor, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.sensor.sensor?(:accelerometer)
  def self.sensor
    Sensor if Native::Sensor.open?
  end

  # Lota::Video, as love.video, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.video # => Lota::Video
  def self.video
    Video if Native::Video.open?
  end

  # Lota::Sound, as love.sound, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.sound # => Lota::Sound
  def self.sound
    Sound if Native::Sound.open?
  end

  # Lota::Audio, as love.audio, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.audio.play(@click)
  def self.audio
    Audio if Native::Audio.open?
  end

  # Lota::Physics, as love.physics, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.physics.meter # => 30
  def self.physics
    Physics if Native::Physics.open?
  end

  # Lota::Math, as love.math, or +nil+ when the module is not open.
  #
  # === Example
  #
  #   lota.math.random(6)
  def self.math
    Math if Native::Math.open?
  end

  # Lota::System, as love.system, or +nil+ when the module is not open.
  # boot.lua opens love.system before conf.lua runs, whatever the settings
  # say, and so does the lota program.
  #
  # === Example
  #
  #   lota.system.clipboard_text = "Copied!"
  def self.system
    System if Native::System.open?
  end

  # Lota::Window, as love.window, or +nil+ when the module is not open,
  # and in a thread's code, as love.window is in a LÖVE thread.
  #
  # === Example
  #
  #   lota.window.title = "Asteroids"
  def self.window
    Window if Ractor.main? && Native::Window.open?
  end
end

# Ruby's Kernel, to which Lota adds one private method, +lota+.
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
