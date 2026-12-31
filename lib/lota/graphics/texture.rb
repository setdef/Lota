# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Texture < Object
      # Wraps a Texture the engine made. Every Texture the engine hands
      # to Ruby passes through here, and the same engine texture comes back
      # as the same Texture, as LÖVE pushes the same object for it, so
      # Lota::Graphics.canvas is the Texture Lota::Graphics.canvas= set.
      private_class_method def self.from_native(native)
        found = native.instance_variable_get(:@lota)
        return found if found

        texture = allocate
        texture.instance_variable_set(:@native, native)
        native.instance_variable_set(:@lota, texture)
        texture
      end

      # :call-seq:
      #   new(image, **settings)
      #   new(width, height, layers = nil, **settings)
      def self.new(*arguments, **settings)
        native = Native::TextureSettings.new
        image = arguments.first
        if TextureSettings.number?(image)
          TextureSettings.read_size(native, arguments, 2..3, "array")
          TextureSettings.read(native, settings, opt: true, check_type: true, check_dimensions: false)
          return from_native(Native::Graphics.new_empty_texture(native))
        end

        TextureSettings.check_count(arguments, 1..1)
        dpiscaleset = TextureSettings.read(native, settings, opt: true, check_type: false, check_dimensions: false)
        from_native(Native::Graphics.new_texture(native, dpiscaleset, TextureSettings.images(image)))
      end

      def canvas?
        @native.canvas?
      end

      def width(mipmap = nil)
        @native.width(mipmap)
      end

      def height(mipmap = nil)
        @native.height(mipmap)
      end

      def dimensions(mipmap = nil)
        @native.dimensions(mipmap)
      end

      def depth(mipmap = nil)
        @native.depth(mipmap)
      end

      def layer_count
        @native.layer_count
      end

      def mipmap_count
        @native.mipmap_count
      end

      def pixel_width(mipmap = nil)
        @native.pixel_width(mipmap)
      end

      def pixel_height(mipmap = nil)
        @native.pixel_height(mipmap)
      end

      def pixel_dimensions(mipmap = nil)
        @native.pixel_dimensions(mipmap)
      end

      def dpi_scale
        @native.dpi_scale
      end

      def texture_type
        @native.texture_type.to_sym
      end

      def format
        @native.format.to_sym
      end

      def view_formats
        @native.view_formats.map(&:to_sym)
      end

      def new_image_data(slice = nil, mipmap = nil, x = nil, y = nil, width = nil, height = nil)
        Deprecation.mark("Lota::Graphics::Texture#new_image_data", :method, :renamed, "Lota::Graphics.readback_texture",
          where: Deprecation.where(caller_locations(1, 1)))
        Graphics.__send__(:check_slice, 1, self, slice, [mipmap, x])
        Graphics.__send__(:check_rectangle, 3, x, [y, width, height])
        native = @native.new_image_data([slice, mipmap, x, y, width, height])
        Lota::Image::ImageData.__send__(:from_native, native)
      end

      def format_linear?
        @native.format_linear?
      end

      def compressed?
        @native.compressed?
      end

      def compute_writable?
        @native.compute_writable?
      end

      def readable?
        @native.readable?
      end

      def msaa
        @native.msaa
      end

      def mipmap_mode
        @native.mipmap_mode.to_sym
      end

      def debug_name
        @native.debug_name
      end

      def filter=(filter)
        min, mag, anisotropy = ArgumentCount.written(filter, 1..3)
        anisotropy = Lua.opt_number(anisotropy, 1)
        @native.set_filter(EnumName.of(min), mag && EnumName.of(mag), anisotropy)
      end

      def filter
        min, mag, anisotropy = @native.filter
        [min.to_sym, mag.to_sym, anisotropy]
      end

      def mipmap_filter=(filter)
        mode, sharpness = ArgumentCount.written(filter, 1..2)
        sharpness = Lua.opt_number(sharpness, 0)
        @native.set_mipmap_filter(mode && EnumName.of(mode), sharpness)
      end

      def mipmap_filter
        case @native.mipmap_filter
        in [String => mode, Float => sharpness] then [mode.to_sym, sharpness]
        end
      end

      def wrap=(wrap)
        horizontal, vertical, depth = ArgumentCount.written(wrap, 1..3)
        @native.set_wrap(EnumName.of(horizontal), vertical && EnumName.of(vertical), depth && EnumName.of(depth))
      end

      def wrap
        horizontal, vertical, depth = @native.wrap
        [horizontal.to_sym, vertical.to_sym, depth.to_sym]
      end

      def depth_sample_mode=(mode)
        @native.set_depth_sample_mode(mode && EnumName.of(mode))
      end

      def depth_sample_mode
        @native.depth_sample_mode&.to_sym
      end

      def generate_mipmaps
        @native.generate_mipmaps
      end

      def replace_pixels(imagedata, slice = nil, mipmap = nil, x = nil, y = nil, reloadmipmaps = nil, srcmipmap = nil)
        unless imagedata.is_a?(Lota::Image::ImageData) || imagedata.is_a?(Lota::Image::CompressedImageData)
          raise TypeError, "wrong argument type #{imagedata.class} (expected Lota::Image::ImageData)"
        end

        Graphics.__send__(:check_slice, 2, self, slice, [mipmap, x])
        ArgumentCount.none_after(3, y.nil? && reloadmipmaps.nil?) if x.nil?
        ArgumentCount.none_after(6, srcmipmap.nil?) if imagedata.is_a?(Lota::Image::ImageData)
        @native.replace_pixels(imagedata.native, [slice, mipmap, x, y, reloadmipmaps, srcmipmap])
        nil
      end

      def render_to(slice = nil, &block)
        raise ArgumentError, "no block given" unless block

        # A 2D texture has no slice, and nothing comes after it.
        ArgumentCount.none_after(0, slice.nil?) if texture_type == :"2d"
        @native.render_to(slice, block)
        nil
      end
    end
  end
end
