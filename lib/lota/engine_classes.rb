# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  # The class of Lota's for each engine object, where only the engine says
  # what the object is, as when it leaves the event queue. A class takes the
  # name LÖVE gives the type (rule 18 of
  # doc/contributors/design/translation.md), so the name finds it. :nodoc:
  module EngineClasses
    # +parent+'s subclasses, theirs, and so on.
    private_class_method def self.under(parent)
      parent.subclasses.flat_map { |subclass| [subclass, *under(subclass)] }
    end

    # LÖVE's name for each type to the class of Lota's that wraps it. Every
    # Ractor reads it. :nodoc:
    BY_TYPE = Ractor.make_shareable(under(Object).to_h { |wrapper| [wrapper.name.to_s.split("::").last, wrapper] })

    # The Lota object of +native+, an engine object of Lota::Native's.
    # :nodoc:
    def self.wrap(native)
      BY_TYPE.fetch(native.object_type).__send__(:from_native, native)
    end
  end
  private_constant :EngineClasses
end
