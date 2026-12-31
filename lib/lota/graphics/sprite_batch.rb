# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    # Many sprites of one texture, drawn at once, matching LÖVE's
    # SpriteBatch class (src/modules/graphics/SpriteBatch.h).
    #
    # Each call to Lota::Graphics.draw costs the time of a call from Ruby
    # into the engine, and the graphics card's time to start drawing. A
    # batch keeps its sprites' places on the graphics card, so a tile map
    # or a swarm of particles draws in one call, however many sprites it
    # has. It is the way to draw many sprites, in Lota as in LÖVE.
    #
    # Add each sprite once, with add, change it with set when it moves,
    # and draw the whole batch with Lota::Graphics.draw.
    #
    # === Example
    #
    #   tiles = Lota::Graphics::Image.new("assets/tiles.png")
    #   grass = Lota::Graphics::Quad.new(0, 0, 16, 16, tiles)
    #   map = Lota::Graphics::SpriteBatch.new(tiles, 40 * 30)
    #   40.times { |x| 30.times { |y| map.add(grass, x * 16, y * 16) } }
    #
    #   def Lota.draw = Lota::Graphics.draw(map)
    class SpriteBatch < Object
      # Wraps a SpriteBatch the engine made.
      private_class_method def self.from_native(native)
        batch = allocate
        batch.instance_variable_set(:@native, native)
        batch
      end

      # Makes a batch, matching love.graphics.newSpriteBatch
      # (src/modules/graphics/wrap_Graphics.cpp, w_newSpriteBatch).
      #
      # [texture] Lota::Graphics::Texture the sprites are drawn from.
      # [size] Integer number of sprites the batch holds, 1000 when +nil+
      #   or left out. LÖVE grows it when a sprite is added to a full batch.
      # [usage] How often the sprites change, which tells the graphics card
      #   where to keep them: +:dynamic+ (the default when left out),
      #   +:static+, or +:stream+.
      #
      # Raises TypeError for a +texture+ that is not a Texture,
      # ArgumentError for an unknown +usage+, RuntimeError with LÖVE's
      # message when no window is open, and ThreadError off the main
      # thread.
      #
      # === Examples
      #
      #   Lota::Graphics::SpriteBatch.new(tiles)
      #   Lota::Graphics::SpriteBatch.new(tiles, 5000, :static)
      def self.new(texture, size = nil, *usage)
        raise ArgumentError, "wrong number of arguments (given #{usage.size + 2}, expected 1..3)" if usage.size > 1
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        from_native(Native::Graphics.new_sprite_batch(texture.__send__(:native), size, usage.empty? ? nil : EnumName.of(usage.first)))
      end

      # Adds a sprite, matching SpriteBatch:add
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_add), and
      # returns its Integer index, counting from 1, for set.
      #
      # [quad] Lota::Graphics::Quad of the part of the texture the sprite
      #   shows; the whole texture when left out.
      # [placement] Where the sprite goes, as Lota::Graphics.draw places a
      #   texture: its position, angle, scale, origin, and shear, each
      #   taking its default when +nil+ or left out; or a
      #   Lota::Math::Transform in their place.
      #
      # :call-seq:
      #   add(x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add(quad, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add(transform)
      #   add(quad, transform)
      #
      # Raises ArgumentError for more than nine numbers, TypeError for a
      # +nil+ in place of a quad with numbers after it, as LÖVE raises, or
      # for a number of the wrong type, and ThreadError off the main thread.
      #
      # === Examples
      #
      #   batch.add(100, 50)
      #   batch.add(grass, 16, 0, 0, 2) # twice the size
      def add(quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil, kx = nil,
        ky = (no_ky = true) && nil
      )
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        @native.add(native_quad, placement)
      end

      # Replaces the sprite at +index+, counting from 1, as add made it,
      # matching SpriteBatch:set (src/modules/graphics/wrap_SpriteBatch.cpp,
      # w_SpriteBatch_set). It takes the quad and placement add takes.
      #
      # Raises what add raises, and RuntimeError with LÖVE's message for an
      # index the batch does not hold.
      #
      # === Example
      #
      #   batch.set(id, grass, player_x, player_y)
      def set(index, quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
        kx = nil, ky = (no_ky = true) && nil
      )
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        @native.set(index, native_quad, placement)
      end

      # Adds a sprite drawn from one layer of the batch's array texture,
      # matching SpriteBatch:addLayer
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_addLayer),
      # and returns its Integer index, counting from 1, for layer=.
      #
      # [layer] Integer layer of the texture, counting from 1.
      # [quad] Lota::Graphics::Quad of the part of the layer the sprite
      #   shows; the whole layer when left out.
      # [placement] Where the sprite goes, as add places one.
      #
      # Only a batch of an array texture, such as
      # Lota::Graphics::ArrayImage.new makes, has layers.
      #
      # :call-seq:
      #   add_layer(layer, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add_layer(layer, quad, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
      #   add_layer(layer, transform)
      #   add_layer(layer, quad, transform)
      #
      # Raises what add raises, and RuntimeError with LÖVE's message for a
      # batch of a texture that is not an array texture or a layer it does
      # not have.
      #
      # === Example
      #
      #   frames = Lota::Graphics::SpriteBatch.new(Lota::Graphics::ArrayImage.new(%w[a.png b.png]))
      #   frames.add_layer(2, 100, 50)
      def add_layer(layer, quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
        kx = nil, ky = (no_ky = true) && nil
      )
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        @native.add_layer(layer, native_quad, placement)
      end

      # Replaces the sprite at an index, counting from 1, as add_layer made
      # it, matching SpriteBatch:setLayer
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_setLayer).
      #
      # [sprite] The Integer index, then what add_layer takes, as an Array
      #   (rule 6 of doc/contributors/design/translation.md).
      #
      # Raises ArgumentError without an index and a layer, what add_layer
      # raises, and RuntimeError with LÖVE's message for an index the batch
      # does not hold.
      #
      # === Example
      #
      #   frames.layer = id, 1, 100, 50
      def layer=(sprite)
        values = sprite.is_a?(Array) ? sprite : [sprite]
        if values.size < 2 || values.size > 12
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2..12)"
        end

        index, layer, quad, x, y, r, sx, sy, ox, oy, kx, ky = values
        native_quad, placement = quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, values.size < 4, values.size < 5,
          values.size < 12)
        @native.set_layer(index, layer, native_quad, placement)
      end

      # SPDX-SnippetBegin
      # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
      # SPDX-License-Identifier: Zlib

      # The engine's quad, or +nil+, and the placement after it, as
      # w_SpriteBatch_add_or_set and w_SpriteBatch_addLayer_or_setLayer
      # read them (src/modules/graphics/wrap_SpriteBatch.cpp:36-83): a
      # Quad or none, then a Lota::Math::Transform, whose engine object
      # goes as it is, or the numbers luax_checkstandardtransform
      # (wrap_SpriteBatch.h:32-64) reads in its place. A +nil+ in place of
      # the quad, with anything after it, is a missing quad.
      private def quad_and_placement(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_x, no_y, no_ky)
        if quad.is_a?(Math::Transform)
          ArgumentCount.refuse_after(1) unless no_x
          return [nil, quad.native]
        end

        raise TypeError, "wrong argument type nil (expected Lota::Graphics::Quad)" if quad.nil? && !x.nil?
        if x.is_a?(Math::Transform)
          ArgumentCount.refuse_after(2) unless no_y
          return [Graphics.__send__(:transform_quad, quad).native, x.native]
        end

        [quad.is_a?(Quad) ? quad.native : nil, Graphics.__send__(:placement_after, quad, x, y, r, sx, sy, ox, oy, kx, ky, no_ky)]
      end

      # SPDX-SnippetEnd

      # Removes every sprite, matching SpriteBatch:clear
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_clear).
      #
      # === Example
      #
      #   batch.clear
      #   batch.count # => 0
      def clear
        @native.clear
      end

      # Sends sprites added or set since the batch was last drawn to the
      # graphics card now, rather than when the batch is next drawn,
      # matching SpriteBatch:flush (src/modules/graphics/wrap_SpriteBatch.cpp,
      # w_SpriteBatch_flush).
      #
      # === Example
      #
      #   batch.flush
      def flush
        @native.flush
      end

      # Sets the texture the sprites are drawn from,
      # matching SpriteBatch:setTexture
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_setTexture).
      #
      # Raises TypeError for a +texture+ that is not a Texture,
      # RuntimeError with LÖVE's message for a texture of another kind, such
      # as an array texture for a batch of a 2D one, and ThreadError off the
      # main thread.
      #
      # === Example
      #
      #   batch.texture = night_tiles
      def texture=(texture)
        raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

        @native.set_texture(texture.native)
      end

      # The Lota::Graphics::Texture the sprites are drawn from,
      # matching SpriteBatch:getTexture
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_getTexture).
      #
      # === Example
      #
      #   batch.texture.width # => 256
      def texture
        Texture.__send__(:from_native, @native.texture)
      end

      # Sets the color the sprites added or set from now on are drawn in,
      # matching SpriteBatch:setColor
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_setColor).
      #
      # [color] Red, green, blue, and optionally alpha, each a Float or
      #   Integer from 0 to 1, as one Array; alpha is 1 when left out.
      #
      # Sprites already in the batch keep their color. The color drawing
      # is tinted with, Lota::Graphics.color, tints the whole batch too.
      #
      # An Array is LÖVE's table form, which reads its first four elements
      # (more raise ArgumentError). Raises TypeError, with LÖVE's message,
      # for a red, green, or blue that is not a number, as when the Array
      # has fewer than three elements, and for an alpha that is neither a
      # number nor +nil+. Raises ThreadError off the main thread.
      #
      # === Example
      #
      #   batch.color = 1, 0, 0 # red from now on
      def color=(color)
        ArgumentCount.check(color.size, 3..4) if color.is_a?(::Array) && color.size > 4
        Graphics.__send__(:color_components, color, "Lota::Graphics::SpriteBatch#color=") do |red, green, blue, alpha|
          @native.set_color(red, green, blue, alpha)
        end
      end

      # The color sprites are added in, as an Array of red, green, blue,
      # and alpha, each a Float, matching SpriteBatch:getColor
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_getColor).
      # It starts as opaque white.
      #
      # === Example
      #
      #   batch.color # => [1.0, 1.0, 1.0, 1.0]
      def color
        @native.color
      end

      # The Integer number of sprites in the batch,
      # matching SpriteBatch:getCount
      # (src/modules/graphics/wrap_SpriteBatch.cpp, w_SpriteBatch_getCount).
      #
      # === Example
      #
      #   batch.count # => 1200
      def count
        @native.count
      end

      # The Integer number of sprites the batch holds before it grows,
      # matching SpriteBatch:getBufferSize
      # (src/modules/graphics/wrap_SpriteBatch.cpp,
      # w_SpriteBatch_getBufferSize).
      #
      # === Example
      #
      #   Lota::Graphics::SpriteBatch.new(tiles, 5000).buffer_size # => 5000
      def buffer_size
        @native.buffer_size
      end

      # Draws only some of the sprites, matching SpriteBatch:setDrawRange
      # (src/modules/graphics/wrap_SpriteBatch.cpp,
      # w_SpriteBatch_setDrawRange).
      #
      # [range] The Integer index of the first sprite to draw, counting from
      #   1, and the Integer number of sprites, as two values or an Array;
      #   or +nil+ to draw every sprite again, as LÖVE's form without
      #   arguments does.
      #
      # Raises ArgumentError for any count of values but 2, RuntimeError
      # with LÖVE's message for a range that starts before the first sprite
      # or counts none, and ThreadError off the main thread.
      #
      # === Examples
      #
      #   batch.draw_range = 1, 100
      #   batch.draw_range = nil
      def draw_range=(range)
        if range.nil?
          @native.set_draw_range
        else
          values = Array(range)
          raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 2)" unless values.size == 2

          ArgumentCount.none_after(1, values.last.nil?) if values.first.nil?
          @native.set_draw_range(values.fetch(0), values.fetch(1))
        end
      end

      # The sprites drawn, as an Array of the index of the first, counting
      # from 1, and how many, or an empty Array when every sprite is drawn,
      # matching SpriteBatch:getDrawRange
      # (src/modules/graphics/wrap_SpriteBatch.cpp,
      # w_SpriteBatch_getDrawRange), which returns nothing then: a function
      # that returns several values returns an Array of all it returns
      # (rule 4 of doc/contributors/design/translation.md), so <tt>.first</tt>
      # is +nil+ where Lua's first result is.
      #
      # === Examples
      #
      #   batch.draw_range # => []
      #   batch.draw_range = 1, 100
      #   batch.draw_range # => [1, 100]
      def draw_range
        @native.draw_range
      end

      # Takes an attribute from a buffer or a mesh for each sprite,
      # matching SpriteBatch:attachAttribute
      # (src/modules/graphics/wrap_SpriteBatch.cpp,
      # w_SpriteBatch_attachAttribute).
      #
      # [name] The String name of the vertex attribute to give the shader.
      # [source] The Lota::Graphics::GraphicsBuffer, or the Mesh with a
      #   vertex buffer of its own, that holds it.
      #
      # It stays attached as long as the batch lives, so it has no block
      # form. Returns +nil+. Raises RuntimeError with LÖVE's message for
      # an attribute the source lacks or a mesh with no vertex buffer,
      # and TypeError for a source that is neither.
      #
      # === Example
      #
      #   batch.attach_attribute("Tint", tints)
      def attach_attribute(name, source)
        return @native.attach_buffer(name, source.native) if source.is_a?(GraphicsBuffer)

        raise TypeError, "wrong argument type #{source.class} (expected Lota::Graphics::Mesh)" unless source.is_a?(Mesh)

        @native.attach_mesh(name, source.native)
      end
    end
  end
end
