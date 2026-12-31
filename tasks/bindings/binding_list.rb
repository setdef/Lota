# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Bindings
  # Runs the file of a list at +path+, in which each of +words+ calls +list+'s
  # method of that name, and returns +list+. It loads the file, since Coverage
  # counts no code that a program evaluates from a String.
  def self.run_list(path, list, *words)
    vocabulary = Module.new
    words.each do |word|
      vocabulary.define_method(word) { |*arguments, **options| list.public_send(word, *arguments, **options) }
    end
    Kernel.load(File.expand_path(path), vocabulary)
    list
  end

  # Which LÖVE functions Lota::Native binds, and how, as ext/lota/bindings.rb
  # lists them.
  #
  # The generator writes a binding from a wrap function, but which
  # functions Lota binds, and which of a function's forms, is each story's
  # choice: Lota::Graphics.rectangle binds love.graphics.rectangle without
  # its rounded corners until a game needs them. Some bindings stay
  # hand-written because they are not a wrap function's straight-line
  # code (love.graphics.present hands LÖVE a screenshot callback). The
  # list records both, each hand-written one with its reason.
  class BindingList
    # A LÖVE function the generator binds.
    #
    # [love_name] Its name in LÖVE's notation (love.graphics.rectangle,
    #   Texture:isCanvas).
    # [arguments] How many of its arguments Lota binds, not counting a
    #   method's object; a form that reads more is left out.
    # [assume] Conditions in its body, by their C++ text, that pick the
    #   form Lota binds (lua_istable(L, 1) => false).
    # [reason] Why the form is limited, when it is.
    # [native] The form's name in Lota::Native, where it is one of several
    #   that Lota binds apart, or nil for the name the rules give.
    # [nil_when] When the engine returns a null pointer for the object it
    #   pushes, which LÖVE's headers don't say, or nil where it never does.
    class Generated < Data.define(:love_name, :arguments, :assume, :reason, :native, :nil_when)
      def initialize(native: nil, nil_when: nil, **members)
        super
      end
    end

    # A LÖVE function bound by hand, with the reason it is not generated, and
    # which of GROUNDS that is.
    class HandWritten < Data.define(:love_name, :ground, :reason)
    end

    # Why a function may be bound by hand, which ext/lota/bindings.rb explains.
    GROUNDS = %i[ruby cost].freeze

    # A LÖVE function whose wrap_*.lua code replaces its C++, which Lota
    # ports by hand from the Lua (doc/contributors/design/translation.md). The
    # generator knows which Lua replaces which C++, so the reason is its own:
    # the file, the line, and the guards it runs behind.
    #
    # [note] What else the port does, when it says more than the Lua.
    class FromLua < Data.define(:love_name, :note)
    end

    # Raised for an entry the list cannot hold.
    class Invalid < StandardError; end

    attr_reader :generated, :hand_written, :from_lua

    # Reads the list at +path+.
    def self.load(path)
      Bindings.run_list(path, new, :generate, :generate_forms, :bound_by_hand, :bound_from_lua)
    end

    def initialize
      @generated = []
      @hand_written = []
      @from_lua = []
      @unraised = {}
      @left_out = {}
    end

    # Lists +love_name+ for the generator. +list+ is the position of the list
    # it reads, where LÖVE takes a table or every argument from there on:
    # Ruby passes an Array for both, so the binding is the table's form.
    def generate(love_name, arguments: nil, assume: {}, list: nil, reason: nil, nil_when: nil, unraised: {}, left_out: {})
      raise Invalid, "#{love_name} limits its form without a reason" if (arguments || assume.any?) && reason.nil?
      raise Invalid, "#{love_name} returns nil without saying when" if nil_when&.strip&.empty?

      excuse(love_name, unraised)
      leave_out(love_name, left_out)
      assume = { "lua_istable(L, #{list})" => true, **assume } if list
      @generated << Generated.new(love_name:, arguments:, assume:, reason:, nil_when:)
    end

    # Lists +love_name+ for the generator to bind once for each of its
    # +forms+, where LÖVE chooses one by what kind of value it is given and
    # Rice passes one C++ type for each argument: Ruby makes the choice, and
    # calls the binding of that form. +forms+ is each form's name in
    # Lota::Native, to the conditions that pick it, as #generate's +assume+.
    # Every condition is true in one form and false in another, so that no
    # form of LÖVE's goes unlisted, but for those +always+ has, each to why the
    # other side of it is never needed.
    def generate_forms(love_name, forms, always: {}, unraised: {}, left_out: {})
      always.each do |condition, reason|
        raise Invalid, "#{love_name} always has #{condition} without a reason" if reason.to_s.strip.empty?
      end
      (forms.values.flat_map(&:keys).uniq - always.keys).each do |condition|
        missing = [true, false] - forms.values.map { |assume| assume[condition] }
        raise Invalid, "#{love_name} has no form where #{condition} is #{missing.first}" if !missing.empty?
      end

      excuse(love_name, unraised)
      leave_out(love_name, left_out)
      forms.each { |native, assume| @generated << Generated.new(love_name:, arguments: nil, assume:, reason: nil, native:) }
    end

    # Lists +love_name+ as bound by hand on +ground+, one of GROUNDS, for
    # +reason+.
    def bound_by_hand(love_name, ground:, reason:, unraised: {}, left_out: {})
      raise Invalid, "#{love_name} is bound by hand on a ground that isn't one: #{ground}" unless GROUNDS.include?(ground)

      excuse(love_name, unraised)
      leave_out(love_name, left_out)
      @hand_written << HandWritten.new(love_name:, ground:, reason:)
    end

    # Lists +love_name+ as ported by hand from the Lua that replaces its
    # C++ in LÖVE.
    def bound_from_lua(love_name, note: nil, unraised: {})
      excuse(love_name, unraised)
      @from_lua << FromLua.new(love_name:, note:)
    end

    # The error messages of +love_name+'s wrap function that Lota never
    # raises, each as LÖVE writes it, to the reason Lota cannot, which an
    # entry gives as +unraised+ (test/tasks/wrap_messages_test.rb).
    def unraised(love_name)
      @unraised.fetch(love_name, {})
    end

    # The forms of +love_name+ that Lota doesn't have, each by the test that
    # chooses it in LÖVE ("lua_istable 1" for lua_istable(L, 1)), to why
    # Ruby can't express it, which an entry gives as +left_out+
    # (test/tasks/bindings/forms_test.rb).
    def left_out(love_name)
      @left_out.fetch(love_name, {})
    end

    # Every function listed, of every kind.
    def love_names
      (generated.uniq(&:love_name) + hand_written + from_lua).map(&:love_name)
    end

    private def leave_out(love_name, forms)
      forms.each do |form, reason|
        raise Invalid, "#{love_name} leaves out #{form} without a reason" if reason.to_s.strip.empty?
      end
      @left_out[love_name] = forms.dup.freeze unless forms.empty?
    end

    private def excuse(love_name, unraised)
      unraised.each do |message, reason|
        raise Invalid, "#{love_name} leaves out #{message.inspect} without a reason" if reason.to_s.strip.empty?
      end
      @unraised[love_name] = unraised.dup.freeze unless unraised.empty?
    end
  end

  # Names the rules leave open, decided once and recorded with a reason,
  # as binding_exceptions.rb lists them.
  #
  # The translation rules (doc/contributors/design/translation.md) settle
  # names, and a function no rule fits goes to the maintainer as a
  # question. A few such functions were bound before the generator
  # existed, so their names were decided by hand. This file records those
  # decisions, each with why, so the generator reproduces them and the
  # collision report still lists the function.
  class BindingExceptions
    # A Lota::Native name decided outside the rules.
    class Name < Data.define(:love_name, :native, :reason)
    end

    # Raised for an exception without a reason.
    class Invalid < StandardError; end

    attr_reader :names

    # Reads the exceptions at +path+.
    def self.load(path)
      Bindings.run_list(path, new, :native_name)
    end

    def initialize
      @names = []
    end

    # Records that Lota::Native binds +love_name+ as +as+, for +reason+.
    def native_name(love_name, as:, reason:)
      raise Invalid, "#{love_name}'s exception has no reason" if reason.to_s.strip.empty?

      @names << Name.new(love_name:, native: as, reason:)
    end

    # The Name recorded for +love_name+, or nil.
    def native_for(love_name)
      @names.find { |name| name.love_name == love_name }
    end
  end
end
