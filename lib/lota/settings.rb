# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "settings/unknown_settings"

module Lota
  class Settings
    include UnknownSettings

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib
    #
    # Translated from love.init's default settings
    # (vendor/love/src/modules/love/boot.lua:178-238), with the window
    # settings boot.lua reads but does not default (title, stencil, depth,
    # display, and highdpi, lines 405-421), which stay nil until set.

    #--
    class Window
      include UnknownSettings

      attr_accessor :width

      attr_accessor :height

      attr_accessor :x

      attr_accessor :y

      attr_accessor :minwidth

      attr_accessor :minheight

      attr_accessor :fullscreen

      attr_accessor :fullscreentype

      attr_accessor :displayindex

      attr_accessor :vsync

      attr_accessor :msaa

      attr_accessor :borderless

      attr_accessor :icon

      attr_accessor :resizable

      attr_accessor :centered

      attr_accessor :usedpiscale

      attr_accessor :title

      attr_accessor :stencil

      attr_accessor :depth

      attr_accessor :display

      attr_accessor :highdpi

      def initialize
        @width = 800
        @height = 600
        @x = nil
        @y = nil
        @minwidth = 1
        @minheight = 1
        @fullscreen = false
        @fullscreentype = :desktop
        @displayindex = 1
        @vsync = 1
        @msaa = 0
        @borderless = false
        @resizable = false
        @centered = true
        @usedpiscale = true
        @title = nil
        @stencil = nil
        @depth = nil
        @display = nil
        @highdpi = nil
      end
    end

    class Graphics
      include UnknownSettings

      attr_accessor :gammacorrect

      attr_accessor :lowpower

      attr_accessor :renderers

      attr_accessor :excluderenderers

      def initialize
        @gammacorrect = false
        @lowpower = false
        @renderers = nil
        @excluderenderers = nil
      end
    end

    class Modules
      include UnknownSettings

      attr_accessor :data

      attr_accessor :event

      attr_accessor :keyboard

      attr_accessor :mouse

      attr_accessor :timer

      attr_accessor :joystick

      attr_accessor :touch

      attr_accessor :image

      attr_accessor :graphics

      attr_accessor :audio

      attr_accessor :math

      attr_accessor :physics

      attr_accessor :sensor

      attr_accessor :sound

      attr_accessor :system

      attr_accessor :font

      attr_accessor :thread

      attr_accessor :window

      attr_accessor :video

      def initialize
        @data = true
        @event = true
        @keyboard = true
        @mouse = true
        @timer = true
        @joystick = true
        @touch = true
        @image = true
        @graphics = true
        @audio = true
        @math = true
        @physics = true
        @sensor = true
        @sound = true
        @system = true
        @font = true
        @thread = true
        @window = true
        @video = true
      end
    end

    class Audio
      include UnknownSettings

      attr_accessor :mixwithsystem

      attr_accessor :mic

      def initialize
        @mixwithsystem = true
        @mic = false
      end
    end

    attr_accessor :title

    attr_accessor :version

    attr_accessor :window

    attr_accessor :graphics

    attr_accessor :modules

    attr_accessor :audio

    attr_accessor :console

    attr_accessor :identity

    attr_accessor :appendidentity

    attr_accessor :externalstorage

    attr_accessor :gammacorrect

    attr_accessor :highdpi

    attr_accessor :renderers

    attr_accessor :excluderenderers

    attr_accessor :trackpadtouch

    def initialize
      @title = "Untitled"
      @version = Native::VERSION
      @window = Window.new
      @graphics = Graphics.new
      @modules = Modules.new
      @audio = Audio.new
      @console = false
      @identity = false
      @appendidentity = false
      @externalstorage = false
      @gammacorrect = nil
      @highdpi = false
      @renderers = nil
      @excluderenderers = nil
      @trackpadtouch = false
    end

    # SPDX-SnippetEnd
  end
end
