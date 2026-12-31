# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # Reads what every test of a process shares: the environment, and what Lota
  # has open of the engine. LeftState says which test left it changed. When
  # Lota gets another setting that a test can change, add its reader here.
  module ::SharedState
    # What the tests share of each module of Lota's that is open, by the
    # method that reads it.
    READERS = {
      Filesystem: %i[source identity require_path c_require_path symlinks_enabled?],
      Window: %i[open? title icon display_sleep_enabled?],
      Keyboard: %i[key_repeat? text_input?],
      Mouse: %i[cursor visible? grabbed? relative_mode],
      Joystick: %i[background_events?],
    }.freeze

    # The graphics state, which LÖVE has only while a window is open.
    GRAPHICS = %i[
      color
      background_color
      blend_state
      canvas
      color_mask
      default_filter
      default_mipmap_filter
      depth_mode
      font
      front_face_winding
      line_join
      line_style
      line_width
      mesh_cull_mode
      point_size
      scissor
      shader
      stack_depth
      stencil_mode
      stencil_state
      wireframe?
    ].freeze

    # The names of the joysticks that the test extension attaches. SDL maps
    # each, and LÖVE lists its mapping from then on, which changes nothing.
    ATTACHED = /,Lota test (?:joystick|gamepad),/

    # The window's settings that follow from where on which display it is. The
    # window manager moves a window when it likes.
    PLACE = %i[x y displayindex refreshrate].freeze

    # The messages the system sends a window on its own, as the window is
    # shown, covered, resized, or given focus (event/sdl/Event.cpp,
    # convertWindowEvent), or as a person moves the mouse over it. Which of
    # them arrive, and when, is up to the system and that person.
    SYSTEM_MESSAGES = %i[exposed occluded visible focus mousefocus mousemoved resize displayrotated themechanged].freeze

    # The value of an environment variable, which can be a secret, so a
    # failure doesn't print it.
    Hidden = ::Data.define(:value) do
      def inspect = "a value of #{value.size} characters"
    end

    # The state now, a value for each name, such as "Lota::Window.title".
    def self.read = environment.merge(engine)

    # The environment's part of the state.
    def self.environment
      ENV.to_h { |name, value| ["ENV[#{name.dump}]", Hidden.new(value)] }
    end

    # The engine's part of the state. Nothing in rake test:unit loads the
    # engine (test/unit_guard.rb), and a test that Minitest runs on another
    # thread, beside others, can't read or change the window or the graphics
    # state.
    def self.engine
      return {} unless defined?(Native::Filesystem) && ::Thread.current == ::Thread.main

      opened = READERS.select { |name, _| Native.const_get(name).open? }
      opened.reduce({}) { |state, (name, readers)| state.merge(settings(Lota.const_get(name), readers)) }
        .merge(window, graphics, gamepad_mappings, conf, messages)
    end

    # Booting reads no conf.rb while Lota.conf is defined, so one that a test
    # leaves defined is what every later test boots with.
    private_class_method def self.conf = { "Lota.conf defined" => Lota.respond_to?(:conf) }

    # The names of the messages that wait in the event queue, less
    # SYSTEM_MESSAGES. The next frame that a test runs would get them. LÖVE
    # shows a message only to whoever takes it, so this empties the queue.
    private_class_method def self.messages
      return {} unless Native::Event.open?

      names = []
      while (message = Native::Event.poll)
        names << message.first.to_s.to_sym
      end
      { "Lota::Event's queue" => names - SYSTEM_MESSAGES }
    end

    private_class_method def self.settings(owner, readers)
      readers.to_h { |reader| ["#{owner}.#{reader}", owner.public_send(reader)] }
    end

    private_class_method def self.window
      return {} unless Native::Window.open? && Lota::Window.open?

      width, height, mode = Lota::Window.mode
      { "Lota::Window.mode" => [width, height, mode.to_h.except(*PLACE)] }
    end

    private_class_method def self.gamepad_mappings
      return {} unless Native::Joystick.open?

      mappings = Lota::Joystick.save_gamepad_mappings.lines(chomp: true).reject { |line| line.match?(ATTACHED) }
      { "Lota::Joystick's gamepad mappings" => mappings.sort }
    end

    private_class_method def self.graphics
      return {} unless Native::Graphics.open? && Lota::Graphics.active?

      corners = [[0, 0], [1, 0], [0, 1]].map { |x, y| Lota::Graphics.transform_point(x, y) }
      settings(Lota::Graphics, GRAPHICS).merge("Lota::Graphics's transformation" => corners)
    end
  end
end
