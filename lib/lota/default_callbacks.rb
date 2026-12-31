# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module DefaultCallbacks
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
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

    def threaderror(t, err)
      raise "Thread error (#{t})\n\n#{err}"
    end

    def errorhandler(msg)
      frames = msg.is_a?(Exception) ? msg.backtrace.to_a : caller
      error = msg
      msg = Callbacks.error_message(msg)

      Callbacks.error_printer(error, frames)

      return unless Native::Window.open?

      if !Native::Graphics.open? || !Native::Event.open? || !Graphics.created? || !Window.open?
        opened = begin
          Native::Graphics.open? && Native::Event.open? && Window.set_mode(800, 600)
        rescue *Callbacks::ERRORS
          # No window, as when set_mode answers false.
        end
        unless opened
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

        # pym permit next-line MethodExpression: the header is one line, and no frame holds its words, so gsub replaces no more than sub does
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

    alias errhand errorhandler

    # SPDX-SnippetEnd
  end

  extend DefaultCallbacks
end
