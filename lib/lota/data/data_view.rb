# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Data
    class DataView < Data
      # Wraps a DataView the engine made.
      private_class_method def self.from_native(native)
        view = allocate
        view.instance_variable_set(:@native, native)
        view.freeze
      end

      def self.new(data, offset, size = nil)
        case data
        when Data then from_native(Native::Data.new_data_view(data.__send__(:native), offset, size))
        else raise TypeError, "wrong argument type #{data.class} (expected Lota::Data)"
        end
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end
    end
  end
end
