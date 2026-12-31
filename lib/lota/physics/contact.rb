# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Physics
    class Contact < Object
      # The Contact that wraps +native+, one for each engine Contact while
      # it lives.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        contact = allocate
        contact.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, contact)
        contact
      end

      def shapes
        first, second = @native.shapes
        [Physics.__send__(:shape, first), Physics.__send__(:shape, second)]
      end

      def children
        @native.children
      end

      def normal
        @native.normal
      end

      def positions
        @native.positions
      end

      def touching?
        @native.touching?
      end

      def enabled?
        @native.enabled?
      end

      def enabled=(enabled)
        @native.set_enabled(enabled)
      end

      def friction
        @native.friction
      end

      def friction=(friction)
        @native.set_friction(friction)
      end

      def reset_friction
        @native.reset_friction
      end

      def restitution
        @native.restitution
      end

      def restitution=(restitution)
        @native.set_restitution(restitution)
      end

      def reset_restitution
        @native.reset_restitution
      end

      def tangent_speed
        @native.tangent_speed
      end

      def tangent_speed=(speed)
        @native.set_tangent_speed(speed)
      end

      def destroyed?
        @native.destroyed?
      end

      def fixtures
        Deprecation.mark("Lota::Physics::Contact#fixtures", :method, :replaced, "Lota::Physics::Contact#shapes",
          where: Deprecation.where(caller_locations(1, 1)))
        shapes
      end
    end
  end
end
