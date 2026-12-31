# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module VolumeTexture
      # :call-seq:
      #   new(images, **settings)
      #   new(width, height, layers, **settings)
      def self.new(*arguments, **settings)
        native = Native::TextureSettings.new
        native.set_type("volume")
        images = arguments.first
        if TextureSettings.number?(images)
          TextureSettings.read_size(native, arguments, 3..3, nil)
          TextureSettings.read(native, settings, opt: true, check_type: false, check_dimensions: false)
          return Texture.__send__(:from_native, Native::Graphics.new_empty_texture(native))
        end

        TextureSettings.check_count(arguments, 1..1)
        dpiscaleset = TextureSettings.read(native, settings, opt: true, check_type: false, check_dimensions: false)
        Texture.__send__(:from_native, Native::Graphics.new_volume_texture(native, dpiscaleset, TextureSettings.images(images)))
      end

      def self.===(object)
        case object
        when Texture then object.texture_type == :volume
        else false
        end
      end
    end
  end
end
