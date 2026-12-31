# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The callbacks Lota defines itself, as callbacks.lua defines love.run
  # under "Default callbacks" (vendor/love/src/modules/love/callbacks.lua:
  # 164-166).
  #
  # A LÖVE game can replace love.run with a loop of its own. Lota extends
  # itself with this module, so a game's <tt>def Lota.run</tt> takes the
  # place of the one here, without Ruby's warning about a redefined
  # method, and can call it with +super+.
  module DefaultCallbacks
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # Runs the game: Lota's default game loop, translated from love.run
    # (vendor/love/src/modules/love/callbacks.lua:168-206).
    #
    # Lota calls <tt>Lota.run</tt> once, after your main.rb has loaded. It
    # calls your load callback, then returns the frame: a lambda Lota calls
    # again and again until it returns the program's exit status. Each
    # frame pumps the event queue and calls the callback for each event,
    # steps the timer and calls your update callback with the time since
    # the last frame, then, while the window is active, resets the
    # transformation, clears to the background color, calls your draw
    # callback, and shows the result. It sleeps a millisecond at the end of
    # each frame, as LÖVE does, so the game does not spin the processor.
    #
    # A quit event ends the game unless your quit callback returns a truthy
    # value, which keeps it running. The frame then returns the status given
    # to Lota::Event.quit, or 0, and in an Array with the quit's second
    # value when it has one, as love.run returns both.
    #
    # Every callback is optional, and each receives as many of LÖVE's
    # arguments as it declares; a required parameter beyond them receives
    # +nil+, as in Lua, and an optional one keeps its default. Numbers LÖVE holds as integers, such as a
    # mouse button or a resized window's width, are Integers; the rest,
    # such as positions and +dt+, are Floats:
    #
    #   load(arguments, raw_arguments)   update(dt)   draw
    #   quit                             keypressed(key, scancode, isrepeat)
    #   keyreleased(key, scancode)       textinput(text)
    #   focus(focused)                   resize(width, height)
    #   visible(visible)                 mousefocus(focused)
    #
    # and the rest of LÖVE's, under LÖVE's names. +load+ receives the
    # game's arguments on the command line, without its path and LÖVE's
    # options, then every argument the +lota+ program received.
    #
    # Define <tt>Lota.run</tt> yourself to replace the loop, as a LÖVE game
    # can replace love.run.
    #
    # === Example
    #
    #   # main.rb
    #   def Lota.load(arguments)
    #     @level = arguments.first || "1"
    #   end
    #
    #   def Lota.update(dt)
    #     @time = (@time || 0) + dt
    #   end
    #
    #   def Lota.keypressed(key)
    #     Lota::Event.quit if key == :escape
    #   end
    def run
      Callbacks.call(:load, Callbacks.parsed_game_arguments, Callbacks.raw_game_arguments)

      # We don't want the first frame's dt to include time taken by love.load.
      Timer.step if Native::Timer.open?

      # Main loop time.
      lambda do
        # Process events.
        if Native::Event.open?
          Event.pump
          status = Callbacks.dispatch
          next status if status
        end

        # Update dt, as we'll be passing it to update
        dt = Native::Timer.open? ? Timer.step : 0

        # Call update and draw
        Callbacks.call(:update, dt) # will pass 0 if love.timer is disabled

        if Native::Graphics.open? && Graphics.active?
          Graphics.origin
          Graphics.clear(*Graphics.background_color)

          Callbacks.call(:draw)

          Graphics.present
        end

        Timer.sleep(0.001) if Native::Timer.open?
        nil
      end
    end

    # Raises the error a thread ended with in the game: Lota's default
    # threaderror callback, translated from love.threaderror
    # (vendor/love/src/modules/love/callbacks.lua:211-213).
    #
    # When a thread's code raises (Lota::Thread::Thread), Lota's loop calls
    # <tt>Lota.threaderror</tt> with the thread and its error, a String,
    # as LÖVE calls love.threaderror. This one raises RuntimeError, with
    # the message "Thread error (", the thread as LÖVE prints it, ")", an
    # empty line, and the thread's error, so the game shows its error
    # screen. Define <tt>Lota.threaderror</tt> yourself to handle a
    # thread's error some other way.
    #
    # === Example
    #
    #   def Lota.threaderror(thread, error)
    #     warn "A loader failed: #{error}"
    #   end
    def threaderror(t, err)
      raise "Thread error (#{t})\n\n#{err}"
    end

    # Shows LÖVE's error screen for +msg+, an error your game raised, and
    # returns the screen's frame: Lota's default error handler, translated
    # from love.errorhandler (vendor/love/src/modules/love/callbacks.lua:
    # 221-349).
    #
    # When your game raises, Lota calls <tt>Lota.errorhandler</tt> with
    # what it raised, as LÖVE calls love.errorhandler
    # (doc/contributors/design/game.md). This one prints the error and its
    # backtrace, then, in the game's window, opening one at 800 by 600 if the
    # game has none, puts the mouse and the drawing state back as they start and
    # shows the error in white, in LÖVE's default font at 15 pixels, on LÖVE's
    # blue: the word "Error", the error's text, and its backtrace under
    # "Traceback", without the frames of Lota's boot files, as LÖVE leaves out
    # those of its boot.lua. Where LÖVE shows a Lua traceback, Lota shows
    # Ruby's backtrace. When no window can open it shows the error in a
    # message box instead and returns +nil+, and without the window module
    # it only prints.
    #
    # The frame it returns pumps and polls the event queue, as the frames
    # of Lota.run do, until the player quits, which exits with the quit's
    # status or 1, or presses Escape, which exits with 1. Ctrl+C copies the
    # error and its backtrace to the clipboard, and a touch asks whether
    # to quit in a message box with a button that copies them. A string
    # +msg+ is shown as given, with the backtrace of where the handler was
    # called.
    #
    # Define <tt>Lota.errorhandler</tt> yourself to replace it, as a LÖVE
    # game can replace love.errorhandler: receive the error, and return a
    # frame for Lota to call until it returns an exit status, or +nil+ to
    # exit with 1. An error your handler raises is printed, and the
    # program exits with 1.
    #
    # === Example
    #
    #   def Lota.errorhandler(error)
    #     File.write("crash.log", error.full_message(highlight: false))
    #     super
    #   end
    def errorhandler(msg)
      frames = msg.is_a?(Exception) ? msg.backtrace.to_a : caller
      error = msg
      msg = Callbacks.error_message(msg)

      Callbacks.error_printer(error, frames)

      return unless Native::Window.open?

      if !Native::Graphics.open? || !Native::Event.open? || !Graphics.created? || !Window.open?
        success = status = nil
        if Native::Graphics.open? && Native::Event.open?
          success, status = begin
            [true, Window.set_mode(800, 600)]
          rescue *Callbacks::ERRORS
            [false, nil]
          end
        end
        unless success && status
          Native::Window.show_message_box("Initialization error", msg, "error", false)
          return
        end
      end

      # Reset state.
      if Native::Mouse.open?
        Mouse.visible = true
        Mouse.grabbed = false
        Mouse.set_relative_mode(false)
        Mouse.cursor = nil if Mouse.cursor_supported?
      end
      if Native::Joystick.open?
        # Stop all joystick vibrations.
        Joystick.joysticks.each(&:set_vibration)
      end
      Audio.stop if Native::Audio.open?

      Graphics.reset
      Graphics.font = Graphics::Font.new(15)

      Graphics.color = 1, 1, 1

      trace = Callbacks.traceback(frames)

      Graphics.origin

      sanitizedmsg = msg.b.scan(/[\x00-\x7F\xC2-\xFD][\x80-\xBF]*/n).join.force_encoding(Encoding::UTF_8)

      err = [] #: Array[String]

      err << "Error\n"
      err << sanitizedmsg

      err << "Invalid UTF-8 string in error message." if sanitizedmsg.bytesize != msg.bytesize

      err << "\n"

      trace.each_line(chomp: true) do |l|
        next if l.empty? || l.match?(/boot(?:_sequence)?.rb/)

        err << l.sub("stack traceback:", "Traceback\n")
      end

      p = err.join("\n")

      p = p.delete("\t")
      # LÖVE also unwraps the names Lua gives code loaded from a string
      # ([string "name"]), which Ruby's backtraces do not have.

      draw = lambda do
        next unless Graphics.active?

        pos = 60
        Graphics.clear(89 / 255.0, 157 / 255.0, 220 / 255.0)
        Graphics.printf(p, pos, pos, Graphics.width - pos)
        Graphics.present
      end

      full_error_text = p
      copy_to_clipboard = lambda do
        next unless Native::System.open?

        System.clipboard_text = full_error_text
        p += "\nCopied to clipboard!"
      end

      p += "\n\nPress Ctrl+C or tap to copy this error" if Native::System.open?

      lambda do
        Event.pump(0.1)

        # Lua returns from inside its for loop; a Ruby block breaks out of
        # Event.poll with the status instead, which the frame returns.
        status = Event.poll do |e, a, b, _c|
          if e == :quit
            break Callbacks.quit_results(a || 1, b)
          elsif e == :keypressed && a == :escape
            break 1
          elsif e == :keypressed && a == :c && Keyboard.down?(:lctrl, :rctrl)
            copy_to_clipboard.call
          elsif e == :touchpressed
            name = Window.title
            name = "Game" if name.empty? || name == "Untitled"
            buttons = ["OK", "Cancel"]
            buttons[2] = "Copy to clipboard" if Native::System.open?
            pressed = Native::Window.show_message_box_with_buttons("Quit #{name}?", "", buttons)
            if pressed == 1
              break 1
            elsif pressed == 3
              copy_to_clipboard.call
            end
          end
        end
        next status if status

        draw.call

        Timer.sleep(0.001) if Native::Timer.open?
        nil
      end
    end

    # Legacy code support: LÖVE keeps love.errhand as another name for
    # love.errorhandler (callbacks.lua:351-352), and boot.lua calls
    # love.errorhandler, or love.errhand only when a game has removed
    # love.errorhandler (boot.lua:476). So does Lota: a game that defines
    # only <tt>Lota.errhand</tt> keeps this default handler, as a LÖVE 12
    # game that defines only love.errhand does.
    alias errhand errorhandler

    # SPDX-SnippetEnd
  end

  extend DefaultCallbacks
end
