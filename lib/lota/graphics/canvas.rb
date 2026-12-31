# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module Canvas
      # :call-seq:
      #   new(width = nil, height = nil, layers = nil, **settings)
      #   new(width:, height:, **settings)
      def self.new(*arguments, **settings)
        native = Native::TextureSettings.new
        if arguments.empty? && !settings.empty?
          dpiscaleset = TextureSettings.read(native, settings, opt: false, check_type: true, check_dimensions: true,
            canvas: true)
          return Texture.__send__(:from_native, Native::Graphics.new_canvas(native, dpiscaleset))
        end

        TextureSettings.check_count(arguments, 0..3)
        width, height, layers = arguments
        size = Native::Graphics.canvas_size if width.nil? || height.nil?
        native.width = Lua.opt_integer(width, size&.first).to_i
        native.height = Lua.opt_integer(height, size&.last).to_i
        unless layers.nil?
          native.layers = TextureSettings.size(layers)
          native.set_type("array")
        end
        dpiscaleset = TextureSettings.read(native, settings, opt: true, check_type: true, check_dimensions: false,
          canvas: true)
        Texture.__send__(:from_native, Native::Graphics.new_canvas(native, dpiscaleset))
      end

      def self.===(object)
        case object
        when Texture then object.canvas?
        else false
        end
      end
    end
  end
end
