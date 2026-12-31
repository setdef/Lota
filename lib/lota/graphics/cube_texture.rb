# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module CubeTexture
      # :call-seq:
      #   new(images, **settings)
      #   new(size, **settings)
      def self.new(*arguments, **settings)
        TextureSettings.check_count(arguments, 1..1)
        native = Native::TextureSettings.new
        native.set_type("cube")
        images = arguments.first
        if TextureSettings.number?(images)
          native.width = native.height = TextureSettings.size(images)
          TextureSettings.read(native, settings, opt: true, check_type: false, check_dimensions: false)
          return Texture.__send__(:from_native, Native::Graphics.new_empty_texture(native))
        end

        dpiscaleset = TextureSettings.read(native, settings, opt: true, check_type: false, check_dimensions: false)
        Texture.__send__(:from_native, Native::Graphics.new_cube_texture(native, dpiscaleset, TextureSettings.images(images)))
      end

      def self.===(object)
        case object
        when Texture then object.texture_type == :cube
        else false
        end
      end
    end
  end
end
