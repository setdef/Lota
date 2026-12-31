# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # Calls a game's callbacks, as LÖVE's callbacks.lua does.
  #
  # A game's callbacks are methods it defines on Lota
  # (doc/contributors/design/game.md). Lota calls one only when the game defined
  # it, and passes it only as many of LÖVE's arguments as it declares (section
  # 3), so <tt>def Lota.keypressed(key)</tt> receives the key alone; a required
  # parameter beyond LÖVE's receives +nil+, as in Lua, and an optional one keeps
  # its default.
  module Callbacks
    # The game's arguments on the command line, without the game's path
    # and LÖVE's options (Lota::Arg), which Lota's loop passes to the load
    # callback first.
    #
    # LÖVE's Lua tables keep the program's own name at negative indices;
    # a Ruby Array has none, so these hold the game's arguments alone.
    @parsed_game_arguments = [] #: Array[String]
    @parsed_game_arguments.freeze

    # Every argument the +lota+ program received, which Lota's loop
    # passes to the load callback second.
    @raw_game_arguments = [] #: Array[String]
    @raw_game_arguments.freeze

    # Each callback #call has called, with the Method it last found and
    # how many arguments that takes.
    @accepted = {} #: Hash[Symbol, [Method, Range[Integer?]]]

    class << self
      # The arguments the game's load callback receives first.
      attr_accessor :parsed_game_arguments

      # The arguments the game's load callback receives second.
      attr_accessor :raw_game_arguments
    end

    # Calls the callback +name+ with as many of +arguments+ as it
    # declares, and returns what it returns, or +nil+ when the game did
    # not define it.
    #
    # A callback that takes a splat receives every argument. A required
    # parameter LÖVE does not pass receives +nil+, as a Lua function
    # receives nil for arguments its caller left out
    # (doc/contributors/design/game.md). An optional parameter LÖVE does not
    # pass keeps its default: Lua has no defaults, so one is the game's own
    # Ruby, which Lota leaves alone. LÖVE passes no keywords, so a keyword
    # parameter keeps its default, and a required one raises ArgumentError, as
    # Ruby does for any call that leaves it out.
    #
    # Lota's loop calls update and draw every frame, so how many arguments
    # a callback takes is kept with the Method it was read from, and read
    # again only when the game has redefined the callback since, and the
    # arguments are passed on as they came when the callback takes that
    # many.
    def self.call(name, *arguments)
      return unless Lota.respond_to?(name)

      method = Lota.method(name)
      known = @accepted[name]
      known = @accepted[name] = [method, accepted(method.parameters)] unless known && known.first == method
      count = arguments.size.clamp(known.last) #: Integer
      return Lota.public_send(name, *arguments) if count == arguments.size

      Lota.public_send(name, *Array.new(count) { |index| arguments[index] })
    end

    # The parameters +callable+ declares, as Method#parameters gives them:
    # a Proc's or a Method's own, or those of the +call+ method of any
    # other object that answers +call+.
    def self.parameters(callable)
      case callable
      when Proc, Method then callable.parameters
      else callable.method(:call).parameters
      end
    end

    # As many of +arguments+ as +parameters+ declare, as #call passes a
    # game's callback (doc/contributors/design/game.md): every one to a splat,
    # +nil+ for each required parameter beyond them, and none for an optional
    # parameter beyond them, which keeps its default. A Proc that is not a
    # lambda declares each of its parameters optional, and so receives as
    # many as it names.
    def self.declared(parameters, arguments)
      count = arguments.size.clamp(accepted(parameters)) #: Integer
      Array.new(count) { |index| arguments[index] }
    end

    # How many arguments +parameters+ take, as #declared counts them: from
    # one for each required parameter to one more for each optional one,
    # or without end with a splat.
    def self.accepted(parameters)
      types = parameters.map(&:first)
      required = types.count(:req)
      types.include?(:rest) ? (required..) : (required..(required + types.count(:opt)))
    end

    # Event arguments that are names in LÖVE (enum strings), by event and
    # position, so that they reach a callback as symbols (rule 9 of
    # doc/contributors/design/translation.md); the positions are those
    # event/sdl/Event.cpp gives them. Every other String, such as the text of a
    # +textinput+, stays a String.
    ENUM_ARGUMENTS = {
      keypressed: [0, 1],
      keyreleased: [0, 1],
      wheelmoved: [2],
      touchpressed: [6],
      touchreleased: [6],
      touchmoved: [6],
      joystickhat: [2],
      gamepadpressed: [1],
      gamepadreleased: [1],
      gamepadaxis: [1],
      joysticksensorupdated: [1],
      sensorupdated: [0],
      displayrotated: [1],
    }.freeze

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib
    #
    # Event arguments LÖVE's C++ holds as integers, by event and position,
    # so that they reach a callback as Integers (rule 14 of
    # doc/contributors/design/translation.md). LÖVE passes every number through
    # its Variant as a double; these are the ones event/sdl/Event.cpp casts to
    # double from an integer: a text edit's start and length (SDL's Sint32,
    # lines 326-327), a mouse button as LÖVE numbers it and its click count (int
    # and Uint8, lines 358-379), a joystick's button, axis, and hat, counting
    # from 1 (Uint8 plus 1, lines 645, 657, and 672), and a rotated display's
    # index, counting from 1 (line 507). A window's new size is the graphics
    # module's int width and height (lines 811-835), while that module is
    # open (argument). A quit's first argument is the program's exit
    # status, which love.cpp's runlove holds as an int
    # (vendor/love/src/love.cpp:282-283). Every other number, such as a
    # position, a wheel's travel, or an axis's value, is a float in SDL or
    # in LÖVE and stays a Float.
    INTEGER_ARGUMENTS = {
      textedited: [1, 2],
      mousepressed: [2, 4],
      mousereleased: [2, 4],
      joystickpressed: [1],
      joystickreleased: [1],
      joystickaxis: [1],
      joystickhat: [1],
      displayrotated: [0],
      resize: [0, 1],
      quit: [0],
    }.freeze

    # SPDX-SnippetEnd

    # The events whose first argument is a touch's id, which LÖVE keeps as a
    # raw pointer and a game only compares, so it stays the Integer the
    # pointer holds, where any other pointer is a Fiddle::Pointer (rule 47
    # of doc/contributors/design/translation.md).
    TOUCHES = %i[touchpressed touchreleased touchmoved].freeze

    # The next message in the event queue, as its name and an Array of its
    # arguments, or +nil+ when the queue is empty.
    #
    # The message's name becomes a Symbol, as do its arguments that are
    # names in LÖVE (ENUM_ARGUMENTS); the strings SDL gives are UTF-8.
    # Numbers LÖVE holds as integers (INTEGER_ARGUMENTS) become Integers,
    # and the rest stay Floats. A table becomes an Array or a Hash, a raw
    # pointer a Fiddle::Pointer, and an engine object Lota's (Lota::Variant).
    def self.poll
      message(Native::Event.poll)
    end

    # +message+, as Native::Event.poll or wait gives it, an Array of the
    # name and its arguments or +nil+, as its name and an Array of its
    # arguments as Ruby sees them (poll).
    def self.message(message)
      return unless message

      name = message.first.to_s.to_sym
      arguments = message.drop(1).map.with_index { |argument, index| argument(name, index, argument) }
      [name, arguments]
    end

    # The argument at +index+ of the event +name+, as Ruby sees it.
    #
    # Without the graphics module, LÖVE's resize gives the window's size in
    # DPI-scaled units, which it computes as doubles
    # (event/sdl/Event.cpp:826-832), so a resize's size is an Integer
    # only while Lota::Graphics is open.
    def self.argument(name, index, argument)
      case argument
      when String
        argument = argument.dup.force_encoding(Encoding::UTF_8)
        ENUM_ARGUMENTS.fetch(name, []).include?(index) ? argument.to_sym : argument
      when Float
        integer = INTEGER_ARGUMENTS.fetch(name, []).include?(index)
        integer &&= Native::Graphics.open? if name == :resize
        integer ? argument.to_i : argument
      when Integer then (index.zero? && TOUCHES.include?(name)) ? argument : Variant.ruby(argument)
      else Variant.ruby(argument)
      end
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib
    #
    # Translated from love.createhandlers
    # (vendor/love/src/modules/love/callbacks.lua:27-162). Each handler
    # takes LÖVE's arguments, with nil for any the message lacks and the
    # rest ignored, as a Lua function does. The audiodisconnected handler, when the game
    # has no callback for it or its callback returns a falsy value, moves
    # playback to the system's default device (callbacks.lua:145-149).

    # Standard callback handlers.
    HANDLERS = {
      keypressed: -> (b = nil, s = nil, r = nil, *) { Callbacks.call(:keypressed, b, s, r) },
      keyreleased: -> (b = nil, s = nil, *) { Callbacks.call(:keyreleased, b, s) },
      textinput: -> (t = nil, *) { Callbacks.call(:textinput, t) },
      textedited: -> (t = nil, s = nil, l = nil, *) { Callbacks.call(:textedited, t, s, l) },
      mousemoved: -> (x = nil, y = nil, dx = nil, dy = nil, t = nil, *) {
        Callbacks.call(:mousemoved, x, y, dx, dy, t)
      },
      mousepressed: -> (x = nil, y = nil, b = nil, t = nil, c = nil, *) {
        Callbacks.call(:mousepressed, x, y, b, t, c)
      },
      mousereleased: -> (x = nil, y = nil, b = nil, t = nil, c = nil, *) {
        Callbacks.call(:mousereleased, x, y, b, t, c)
      },
      wheelmoved: -> (x = nil, y = nil, px = nil, py = nil, dir = nil, *) {
        Callbacks.call(:wheelmoved, x, y, px, py, dir)
      },
      touchpressed: -> (id = nil, x = nil, y = nil, dx = nil, dy = nil, p = nil, t = nil, m = nil, *) {
        Callbacks.call(:touchpressed, id, x, y, dx, dy, p, t, m)
      },
      touchreleased: -> (id = nil, x = nil, y = nil, dx = nil, dy = nil, p = nil, t = nil, m = nil, *) {
        Callbacks.call(:touchreleased, id, x, y, dx, dy, p, t, m)
      },
      touchmoved: -> (id = nil, x = nil, y = nil, dx = nil, dy = nil, p = nil, t = nil, m = nil, *) {
        Callbacks.call(:touchmoved, id, x, y, dx, dy, p, t, m)
      },
      joystickpressed: -> (j = nil, b = nil, *) { Callbacks.call(:joystickpressed, j, b) },
      joystickreleased: -> (j = nil, b = nil, *) { Callbacks.call(:joystickreleased, j, b) },
      joystickaxis: -> (j = nil, a = nil, v = nil, *) { Callbacks.call(:joystickaxis, j, a, v) },
      joystickhat: -> (j = nil, h = nil, v = nil, *) { Callbacks.call(:joystickhat, j, h, v) },
      gamepadpressed: -> (j = nil, b = nil, *) { Callbacks.call(:gamepadpressed, j, b) },
      gamepadreleased: -> (j = nil, b = nil, *) { Callbacks.call(:gamepadreleased, j, b) },
      gamepadaxis: -> (j = nil, a = nil, v = nil, *) { Callbacks.call(:gamepadaxis, j, a, v) },
      joystickadded: -> (j = nil, *) { Callbacks.call(:joystickadded, j) },
      joystickremoved: -> (j = nil, *) { Callbacks.call(:joystickremoved, j) },
      joysticksensorupdated: -> (j = nil, sensor_type = nil, x = nil, y = nil, z = nil, *) {
        Callbacks.call(:joysticksensorupdated, j, sensor_type, x, y, z)
      },
      focus: -> (f = nil, *) { Callbacks.call(:focus, f) },
      mousefocus: -> (f = nil, *) { Callbacks.call(:mousefocus, f) },
      visible: -> (v = nil, *) { Callbacks.call(:visible, v) },
      exposed: -> (*) { Callbacks.call(:exposed) },
      occluded: -> (*) { Callbacks.call(:occluded) },
      quit: -> (*) {},
      threaderror: -> (t = nil, err = nil, *) { Callbacks.call(:threaderror, t, err) },
      resize: -> (w = nil, h = nil, *) {
        next Callbacks.call(:resize, w, h) if Lota.respond_to?(:resize)

        GC.start
      },
      filedropped: -> (f = nil, x = nil, y = nil, *) { Callbacks.call(:filedropped, f, x, y) },
      directorydropped: -> (dir = nil, x = nil, y = nil, *) { Callbacks.call(:directorydropped, dir, x, y) },
      dropbegan: -> (*) { Callbacks.call(:dropbegan) },
      dropmoved: -> (x = nil, y = nil, *) { Callbacks.call(:dropmoved, x, y) },
      dropcompleted: -> (x = nil, y = nil, *) { Callbacks.call(:dropcompleted, x, y) },
      lowmemory: -> (*) {
        Callbacks.call(:lowmemory)
        GC.start
        GC.start
      },
      displayrotated: -> (display = nil, orient = nil, *) { Callbacks.call(:displayrotated, display, orient) },
      localechanged: -> (*) { Callbacks.call(:localechanged) },
      audiodisconnected: -> (sources = nil, *) {
        Audio.set_playback_device unless Callbacks.call(:audiodisconnected, sources)
        nil
      },
      sensorupdated: -> (sensor_type = nil, x = nil, y = nil, z = nil, *) {
        Callbacks.call(:sensorupdated, sensor_type, x, y, z)
      },
      themechanged: -> (*) { Callbacks.call(:themechanged) },
    }.freeze

    # Handles every queued event, as love.run's event loop does
    # (callbacks.lua:177-187), and returns the exit status when one is a
    # quit the game does not cancel, or +nil+.
    #
    # A quit ends the game when its third argument is truthy (a quit an
    # error screen already confirmed, in LÖVE), when the game has no quit
    # callback, or when the quit callback returns a falsy value; the
    # status is its first argument, or 0. love.run returns that and the
    # quit's second argument (callbacks.lua:182, <tt>return a or 0, b</tt>),
    # so a quit with a second argument returns both, as an Array, as does a
    # quit that says <tt>"restart"</tt> in the status's place.
    def self.dispatch
      Event.poll do |name, a, b, c, d, e, f, g, h|
        if name == :quit && (c || !Lota.respond_to?(:quit) || !call(:quit))
          return quit_results(a || 0, b)
        end

        handle(name, a, b, c, d, e, f, g, h)
      end
    end

    # What a frame returns for a quit, from love.run's two results: the
    # +status+ alone, or, with a second +value+ or for a restart, both in an
    # Array.
    def self.quit_results(status, value)
      (status == "restart" || !value.nil?) ? [status, value] : status
    end

    # Runs the handler for the event +name+ with +arguments+, raising
    # RuntimeError, as LÖVE does, for an event it has no handler for.
    def self.handle(name, *)
      HANDLERS.fetch(name) { raise "Unknown event: #{name}" }.call(*)
    end

    # SPDX-SnippetEnd

    # The errors a game's code raises that Lota's error handler takes, as
    # Lua's xpcall takes every error: the StandardError and ScriptError a
    # program's mistakes raise (a SyntaxError in main.rb among them), and
    # SystemStackError, Ruby's stack overflow. SystemExit, Interrupt, and
    # Ruby's other signals pass through to end the program, as Ruby ends it.
    ERRORS = [StandardError, ScriptError, SystemStackError].freeze

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # The text of +error+, as Lua's tostring gives an error's message
    # (callbacks.lua:222). A Lua error's message starts with where it was
    # raised ("main.lua:3: boom"); a Ruby exception's text, as Ruby prints
    # one it does not rescue, is where it was raised and its detailed
    # message ("main.rb:3:in 'Lota.update': boom (RuntimeError)"). Anything
    # else a game passes an error handler is its +to_s+.
    def self.error_message(error)
      return error.to_s unless error.is_a?(Exception)

      message = error.detailed_message(highlight: false)
      location = error.backtrace&.first
      location ? "#{location}: #{message}" : message
    end

    # The Ruby counterpart of Lua's debug.traceback for +frames+, the
    # backtrace of an exception, or of where the error handler was called
    # for anything else: "stack traceback:" and a line for each frame,
    # starting with a tab, as debug.traceback lays them out.
    def self.traceback(frames)
      ["stack traceback:", *frames.map { |frame| "\t#{frame}" }].join("\n")
    end

    # Prints +error+ and its traceback, as error_printer does
    # (callbacks.lua:217-219, and boot.lua:462-464, its copy): "Error: ",
    # the error's text, and its traceback without the outermost frame,
    # which error_printer drops. +frames+ is the traceback's frames.
    def self.error_printer(error, frames = error.is_a?(Exception) ? error.backtrace.to_a : caller)
      puts "Error: #{error_message(error)}\n#{traceback(frames)}".sub(/\n[^\n]+\z/, "")
    end

    # SPDX-SnippetEnd
  end
  private_constant :Callbacks
end
