# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Filesystem
    class FileData < Data
      # Wraps a FileData the engine made, such as one
      # Lota::Image::ImageData#encode returns.
      private_class_method def self.from_native(native)
        file_data = allocate
        file_data.instance_variable_set(:@native, native)
        file_data.freeze
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
        freeze
      end

      def filename
        @native.filename
      end

      def extension
        @native.extension
      end
    end
  end
end
