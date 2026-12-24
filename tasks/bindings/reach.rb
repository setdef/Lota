# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Bindings
  # The C++ one wrap function runs that can read its arguments: its own body,
  # that of each function of its file, or template of a wrap header, that it
  # calls, and that of each of the engine's that reads the lua_State for
  # them.
  class Reach
    # A call of a function, or of a template, as w_Data_getT<float>(L) is.
    CALLED = /\b([A-Za-z_]\w*)\s*(?:<\s*[\w:]+\s*>)?\s*\(/
    # A call of one of the engine's functions from a wrap file: a method, a
    # callback's constructor, or, between the engine's, a plain call.
    METHOD_CALLED = /(?:->|\.)(\w+)\s*\(\s*L\b|\b(\w+Callback)\s+\w+\s*\(\s*L\b/
    PLAIN_CALLED = /\b(\w+)\s*\(\s*L\b/

    # A body of C++, and whether its first argument is the object a method
    # was called on: an engine function is handed the arguments without it.
    class Body < Data.define(:text, :object_first)
    end

    # [function] A Catalog::LoveFunction.
    # [helpers] The functions LÖVE's wrap files share, by name, each as the
    #   function and those of its file, such as luax_checkstandardtransform,
    #   which reads where a sprite goes (Choices.shared_helpers).
    # [engine] The LoveEngine it calls into.
    def initialize(function, helpers, engine)
      @function = function
      @helpers = helpers
      @engine = engine
    end

    # Every Body the function reaches.
    def bodies
      wrapped = wrapped_texts
      wrapped.map { |text| Body.new(text:, object_first: !@function.type_name.nil?) } +
        engine_texts(wrapped).map { |text| Body.new(text:, object_first: false) }
    end

    private def wrapped_texts
      known = by_name(@function.wrap.functions)
      follow([@function.definition.name]) do |name|
        found = known[name] || shared(name, known)
        found && [found.body, found.body.scan(CALLED).flatten]
      end
    end

    # The shared function +name+, after adding those of its file to +known+,
    # or nil.
    private def shared(name, known)
      found, *file = @helpers[name]
      known.replace(by_name(file).merge(known)) if found
      found
    end

    private def by_name(functions)
      functions.to_h { |function| [function.name, function] }
    end

    private def engine_texts(wrapped)
      type = @function.type_name.to_s
      follow(wrapped.flat_map { |text| methods_called(text) }) do |name|
        body = @engine.function(name, type)&.body
        body && [body, methods_called(body) + body.scan(PLAIN_CALLED).flatten]
      end
    end

    private def methods_called(text)
      text.scan(METHOD_CALLED).flatten.compact
    end

    # The texts found from +names+ on, each once, where the block gives a
    # name's text and the names that text calls, or nil for a name it
    # doesn't know.
    private def follow(names)
      queue = names.dup
      found = {}
      while (name = queue.shift)
        next if found.key?(name)

        text, called = yield(name)
        next unless text

        found[name] = text
        queue.concat(called)
      end
      found.values
    end
  end
end
