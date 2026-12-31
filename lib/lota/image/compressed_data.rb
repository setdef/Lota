# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Image
    module CompressedData
      def self.new(file)
        native = Native::Image.new_compressed_data(Filesystem.__send__(:native_data, file))
        CompressedImageData.__send__(:from_native, native)
      end

      def self.===(object)
        case object
        when CompressedImageData then true
        else false
        end
      end
    end
  end
end
