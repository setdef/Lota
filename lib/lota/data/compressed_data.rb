# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  class Data
    class CompressedData < Data
      # Wraps a CompressedData the engine made.
      private_class_method def self.from_native(native)
        data = allocate
        data.instance_variable_set(:@native, native)
        data.freeze
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end

      def format
        @native.format.to_sym
      end
    end
  end
end
