# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module Image
      # :call-seq:
      #   new(image, **settings)
      #   new(width, height, layers = nil, **settings)
      def self.new(*, **settings)
        Texture.new(*, **settings)
      end

      def self.===(object)
        case object
        when Texture then true
        else false
        end
      end
    end
  end
end
