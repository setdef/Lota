# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Object
    private_class_method :new

    # Takes +type+ away when a subclass defines +get_type+, LÖVE's getType,
    # so that a call meant for either fails loudly instead of answering the
    # other (rule 16 of doc/contributors/design/translation.md).
    private_class_method def self.method_added(name)
      super
      undef_method(:type) if name == :get_type && method_defined?(:type)
    end

    # The engine's object, for Lota's own methods.
    attr_reader :native
    protected :native

    def object_type
      native.object_type
    end

    def type
      object_type
    end

    def type_of?(name)
      name = name.name if name.is_a?(Symbol)
      raise TypeError, "wrong argument type #{name.class} (expected Symbol or String)" unless Lua.text?(name)

      native.type_of?(Lua.check_text(name))
    end

    def release
      native.release
    end

    def to_s
      native.to_s
    end

    def ==(other)
      equal?(other) || (other.is_a?(Object) && native == other.native)
    end
  end
end
