# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module TextureView
      def self.new(texture, format: nil, type: nil, mipmapstart: nil, mipmapcount: nil, layerstart: nil, layers: nil,
        debugname: nil
      )
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        settings = [
          format && EnumName.of(format),
          type && EnumName.of(type),
          mipmapstart,
          mipmapcount,
          layerstart,
          layers,
          debugname,
]
        Texture.__send__(:from_native, Native::Graphics.new_texture_view(texture.__send__(:native), settings))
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
