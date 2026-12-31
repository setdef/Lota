# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "graphics/texture_settings"
require_relative "graphics/texture"
require_relative "graphics/array_texture"
require_relative "graphics/array_image"
require_relative "graphics/graphics_buffer"
require_relative "graphics/graphics_readback"
require_relative "graphics/canvas"
require_relative "graphics/canvas_formats"
require_relative "graphics/compute_shader"
require_relative "graphics/cube_texture"
require_relative "graphics/cube_image"
require_relative "graphics/font"
require_relative "graphics/image"
require_relative "graphics/image_font"
require_relative "graphics/image_formats"
require_relative "graphics/mesh"
require_relative "graphics/particle_system"
require_relative "graphics/quad"
require_relative "graphics/render_targets"
require_relative "graphics/shader"
require_relative "graphics/sprite_batch"
require_relative "graphics/stats"
require_relative "graphics/supported"
require_relative "graphics/system_limits"
require_relative "graphics/text"
require_relative "graphics/text_batch"
require_relative "graphics/texture_formats"
require_relative "graphics/texture_types"
require_relative "graphics/texture_view"
require_relative "graphics/video"
require_relative "graphics/volume_texture"
require_relative "graphics/volume_image"

module Lota
  module Graphics
    def self.canvas=(canvas)
      canvas.is_a?(Array) ? set_canvas(*canvas) : set_canvas(canvas)
    end

    # :call-seq:
    #   set_canvas(*canvases)
    #   set_canvas(*canvases, depthstencil: nil, depth: nil, stencil: nil, shaderlayer: nil)
    #   set_canvas(canvases, depthstencil: nil, depth: nil, stencil: nil, shaderlayer: nil)
    def self.set_canvas(*canvases, depthstencil: nil, depth: nil, stencil: nil, shaderlayer: nil)
      RenderTargets.new(canvases, depthstencil:, depth:, stencil:, shaderlayer:).set
    end

    # :call-seq:
    #   clear()
    #   clear(nil)
    #   clear(red, green, blue, alpha = 1, stencil = 0, depth = 1)
    #   clear(color, stencil = 0, depth = 1)
    #   clear(components, *components, stencil = 0, depth = 1)
    def self.clear(*arguments)
      first = arguments.first
      return clear_canvases(arguments) if first.is_a?(Array)

      if [true, false].include?(first)
        raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected 1..3)" if arguments.size > 3

        return Native::Graphics.clear_buffers([first ? [0.0, 0.0, 0.0, 0.0] : nil, arguments[1], arguments[2]])
      end

      red, green, blue, alpha, stencil, depth = arguments
      case arguments.size
      when 0 then Native::Graphics.clear(0.0, 0.0, 0.0, 0.0)
      when 1 then first.nil? ? Native::Graphics.clear(0.0, 0.0, 0.0, 0.0) : raise_clear_arity(arguments.size)
      when 3, 4 then Native::Graphics.clear(number(red), number(green), number(blue), alpha.nil? ? 1.0 : number(alpha))
      when 5, 6
        color = [number(red), number(green), number(blue), alpha.nil? ? 1.0 : number(alpha)]
        Native::Graphics.clear_buffers([color, stencil, depth])
      else raise_clear_arity(arguments.size)
      end
    end

    # The ArgumentError for a count of arguments clear does not take.
    private_class_method def self.raise_clear_arity(count)
      raise ArgumentError, "wrong number of arguments (given #{count}, expected 0 or 3..6)"
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # love.graphics.clear given tables (src/modules/graphics/
    # wrap_Graphics.cpp, w_clear, lines 80-113 and 129-147): the colors
    # run until the first number or boolean, which is the stencil, and the
    # depth follows it. A color is nil, or empty, for none, and its
    # components are numbers, with alpha 1 when left out.
    private_class_method def self.clear_canvases(arguments)
      count = arguments.index { |argument| !argument.nil? && !argument.is_a?(Array) } || arguments.size
      raise ArgumentError, "wrong number of arguments (given #{arguments.size}, expected at most #{count + 2})" if arguments.size > count + 2

      colors = arguments.first(count).map do |color|
        next unless color.is_a?(Array) && !color.empty?

        red, green, blue, alpha = color
        [number(red), number(green), number(blue), alpha.nil? ? 1.0 : number(alpha)]
      end
      Native::Graphics.clear_canvases([colors, arguments[count], arguments[count + 1]])
    end

    # SPDX-SnippetEnd

    #--
    def self.discard(color = true, depthstencil = true)
      Native::Graphics.discard([color, depthstencil])
    end

    def self.readback_texture(texture, slice = nil, mipmap = nil, x = nil, y = nil, width = nil, height = nil,
      dest = nil, destx = nil, desty = nil
    )
      source = texture_argument(texture, "texture")
      check_slice(2, texture, slice, [mipmap, x])
      check_readback_rectangle(x, [y, width, height], dest, [destx, desty])
      native = Native::Graphics.readback_texture(source,
        [slice, mipmap, x, y, width, height, dest&.__send__(:native), destx, desty])
      dest || Lota::Image::ImageData.__send__(:from_native, native)
    end

    def self.readback_texture_async(texture, slice = nil, mipmap = nil, x = nil, y = nil, width = nil, height = nil,
      dest = nil, destx = nil, desty = nil
    )
      source = texture_argument(texture, "texture")
      check_slice(2, texture, slice, [mipmap, x])
      check_readback_rectangle(x, [y, width, height], dest, [destx, desty])
      native = Native::Graphics.readback_texture_async(source,
        [slice, mipmap, x, y, width, height, dest&.__send__(:native), destx, desty])
      GraphicsReadback.__send__(:from_native, native)
    end

    def self.readback_buffer(buffer, offset = nil, size = nil, dest = nil, destoffset = nil)
      check_readback(buffer, dest, destoffset)
      native = Native::Graphics.readback_buffer(buffer.__send__(:native), offset || 0, size, dest&.__send__(:native),
        destoffset || 0)
      dest || Lota::Data::ByteData.__send__(:from_native, native)
    end

    def self.readback_buffer_async(buffer, offset = nil, size = nil, dest = nil, destoffset = nil)
      check_readback(buffer, dest, destoffset)
      native = Native::Graphics.readback_buffer_async(buffer.__send__(:native), offset || 0, size,
        dest&.__send__(:native), destoffset || 0)
      GraphicsReadback.__send__(:from_native, native)
    end

    # The buffer and the destination readback_buffer takes, or TypeError.
    private_class_method def self.check_readback(buffer, dest, destoffset)
      check_buffer(buffer, "buffer")
      ArgumentCount.none_after(4, destoffset.nil?) if dest.nil?
      return if dest.nil? || dest.is_a?(Lota::Data::ByteData)

      raise TypeError, "wrong argument type #{dest.class} for dest (expected Lota::Data::ByteData)"
    end

    # +buffer+, which must be a GraphicsBuffer, or TypeError, as
    # luax_checkbuffer reads one.
    private_class_method def self.check_buffer(buffer, name)
      return if buffer.is_a?(GraphicsBuffer)

      raise TypeError, "wrong argument type #{buffer.class} for #{name} (expected Lota::Graphics::GraphicsBuffer)"
    end

    def self.copy_buffer(source, dest, sourceoffset = nil, destoffset = nil, size = nil)
      check_buffer(source, "source")
      check_buffer(dest, "dest")
      Native::Graphics.copy_buffer(source.__send__(:native), dest.__send__(:native), [sourceoffset, destoffset, size])
    end

    def self.copy_buffer_to_texture(source, dest, sourceoffset = nil, sourcewidth = nil, slice = nil, mipmap = nil,
      x = nil, y = nil, width = nil, height = nil
    )
      check_buffer(source, "source")
      check_rectangle(7, x, [y, width, height])
      native = texture_argument(dest, "dest")
      check_slice(5, dest, slice, [mipmap, x])
      Native::Graphics.copy_buffer_to_texture(source.__send__(:native), native,
        [sourceoffset, sourcewidth, slice, mipmap, x, y, width, height])
    end

    def self.copy_texture_to_buffer(source, dest, slice = nil, mipmap = nil, x = nil, y = nil, width = nil,
      height = nil, destoffset = nil, destwidth = nil
    )
      native = texture_argument(source, "source")
      check_buffer(dest, "dest")
      check_slice(3, source, slice, [mipmap, x])
      check_rectangle(5, x, [y, width, height])
      if slice.nil? && source.texture_type != :"2d"
        raise TypeError, "wrong argument type nil for slice (expected Integer)"
      end

      Native::Graphics.copy_texture_to_buffer(native, dest.__send__(:native),
        [slice, mipmap, x, y, width, height, destoffset, destwidth])
    end

    # Raises ArgumentError for a number +slice+, argument +position+, of the
    # 2D +texture+ with none of +after+, its mipmap and its rectangle's x:
    # LÖVE ignores the slice, and it stands before neither. Another kind of
    # value is left for LÖVE to refuse.
    private_class_method def self.check_slice(position, texture, slice, after)
      return unless slice.is_a?(Numeric) && texture.texture_type == :"2d"

      ArgumentCount.none_after(position - 1, !after.all?(&:nil?))
    end

    # Raises ArgumentError for the +rest+ of a rectangle without its +x+,
    # argument +position+, which LÖVE ignores then.
    private_class_method def self.check_rectangle(position, x, rest)
      ArgumentCount.none_after(position - 1, rest.all?(&:nil?)) if x.nil?
    end

    # Raises what readback_texture and its async form do for a rectangle
    # without its +x+, for the position +at+ without +dest+, and for a +dest+
    # that isn't an ImageData.
    private_class_method def self.check_readback_rectangle(x, rest, dest, at)
      check_rectangle(4, x, rest)
      ArgumentCount.none_after(7, at.all?(&:nil?)) if dest.nil?
      return if dest.nil? || dest.is_a?(Lota::Image::ImageData)

      raise TypeError, "wrong argument type #{dest.class} for dest (expected Lota::Image::ImageData)"
    end

    # The engine's Texture of +texture+, which must be a Texture, or
    # TypeError, as luax_checktexture reads one.
    private_class_method def self.texture_argument(texture, name)
      return texture.__send__(:native) if texture.is_a?(Texture)

      raise TypeError, "wrong argument type #{texture.class} for #{name} (expected Lota::Graphics::Texture)"
    end

    def self.active?
      Native::Graphics.active?
    end

    def self.created?
      Native::Graphics.created?
    end

    def self.reset
      Native::Graphics.reset
    end

    def self.origin
      Native::Graphics.origin
    end

    def self.push(stack = nil, transform = nil)
      ArgumentCount.refuse_after(1) unless transform.nil? || transform.is_a?(Math::Transform)
      Native::Graphics.push(stack && EnumName.of(stack), transform&.__send__(:native))
      return nil unless block_given?

      begin
        yield
      ensure
        Native::Graphics.pop
      end
    end

    def self.pop
      Native::Graphics.pop
    end

    def self.translate(x, y)
      Native::Graphics.translate(x, y)
    end

    def self.scale(sx = 1, sy = nil)
      Native::Graphics.scale(sx, sy)
    end

    def self.shear(kx, ky)
      Native::Graphics.shear(kx, ky)
    end

    def self.rotate(angle)
      Native::Graphics.rotate(angle)
    end

    def self.apply_transform(transform = nil, *placement)
      if transform.is_a?(Math::Transform)
        ArgumentCount.check(placement.size + 1, 1) unless placement.empty?
        return Native::Graphics.apply_transform(transform.__send__(:native))
      end

      Native::Graphics.apply_transform(standard_placement(transform, *placement))
    end

    def self.replace_transform(transform = nil, *placement)
      if transform.is_a?(Math::Transform)
        ArgumentCount.check(placement.size + 1, 1) unless placement.empty?
        return Native::Graphics.replace_transform(transform.__send__(:native))
      end

      Native::Graphics.replace_transform(standard_placement(transform, *placement))
    end

    def self.transform_point(x, y)
      Native::Graphics.transform_point(x, y)
    end

    def self.inverse_transform_point(x, y)
      Native::Graphics.inverse_transform_point(x, y)
    end

    def self.projection=(projection)
      given = projection.is_a?(Array) ? projection : [projection]
      transform = given.first
      if transform.is_a?(Math::Transform)
        ArgumentCount.check(given.size, 1)
        Native::Graphics.set_projection(transform.__send__(:native))
      else
        layout, elements = Math::Transform.__send__(:layout_and_elements, projection)
        Native::Graphics.set_projection_matrix(layout, elements)
      end
    end

    def self.reset_projection
      Native::Graphics.reset_projection
    end

    def self.background_color
      Native::Graphics.background_color
    end

    def self.present
      Native::Graphics.present
    end

    def self.color=(color)
      ArgumentCount.check(color.size, 3..4) if color.is_a?(::Array) && color.size > 4
      color_components(color, "Lota::Graphics.color=") do |red, green, blue, alpha|
        Native::Graphics.set_color(red, green, blue, alpha)
      end
    end

    # The red, green, blue, and alpha of a color as
    # <tt>lua_rawgeti</tt> for 1 through 4 and <tt>luaL_checknumber</tt>
    # read them from a table, which luax_checkcoloredstring,
    # w_setColor, w_setBackgroundColor, and w_SpriteBatch_setColor all do:
    # the elements after the fourth are ignored, though a writer refuses
    # them before it gets here (ArgumentCount), and the alpha is 1 when
    # +nil+. +function+ is Lota's name for the function whose argument it
    # is, for the error. It yields the four to the block and returns what
    # the block returns, so a setter called every frame passes them on
    # without an Array of its own.
    private_class_method def self.color_components(color, function)
      elements = color.is_a?(::Array) ? color : [color]
      red = color_element(elements, 0, function)
      green = color_element(elements, 1, function)
      blue = color_element(elements, 2, function)
      alpha = elements[3].nil? ? 1.0 : color_element(elements, 3, function)
      yield red, green, blue, alpha
    end

    # The number at +index+ of a color's elements, or the TypeError
    # <tt>luaL_checknumber</tt> raises for it at the stack slot
    # +lua_rawgeti+ pushed it to, which counts from the top: LÖVE's
    # message names the function by Lota's name (rule 23 of
    # doc/contributors/design/translation.md).
    private_class_method def self.color_element(elements, index, function)
      value = elements[index]
      return value if value.is_a?(Numeric)

      Lua.number(value) ||
        raise(TypeError, "bad argument ##{index - 4} to '#{function}' (number expected, got #{Lua.type_name(value)})")
    end

    def self.color
      Native::Graphics.color
    end

    def self.line_width=(width)
      Native::Graphics.set_line_width(width)
    end

    def self.line_width
      Native::Graphics.line_width
    end

    def self.line_style=(style)
      Native::Graphics.set_line_style(EnumName.of(style))
    end

    def self.line_style
      Native::Graphics.line_style.to_sym
    end

    def self.rectangle(mode, x, y, width, height, rx = nil, ry = nil, segments = nil)
      ArgumentCount.refuse_after(5) if rx.nil? && !(ry.nil? && segments.nil?)
      Native::Graphics.rectangle(EnumName.of(mode), x, y, width, height, rx, ry, segments)
    end

    def self.circle(mode, x, y, radius, segments = nil)
      Native::Graphics.circle(EnumName.of(mode), x, y, radius, segments)
    end

    def self.ellipse(mode, x, y, radius_x, radius_y = nil, segments = nil)
      Native::Graphics.ellipse(EnumName.of(mode), x, y, radius_x, radius_y, segments)
    end

    def self.arc(drawmode, *arguments)
      arcmode = EnumName.of(arguments.shift) if arguments.first.is_a?(Symbol) || arguments.first.is_a?(String)
      unless arguments.size.between?(5, 6)
        raise ArgumentError, "wrong number of arguments (given #{arguments.size + 1}, expected 6..8)"
      end

      Native::Graphics.arc(EnumName.of(drawmode), arcmode, arguments)
    end

    def self.line(*points)
      first = points.first
      unless first.is_a?(Array) || first.is_a?(Integer) || first.is_a?(Float)
        raise TypeError, "wrong argument type #{first.class} (expected Array or Float)"
      end

      Native::Graphics.line((points.size == 1 && first.is_a?(Array)) ? first : points)
    end

    # :call-seq:
    #   draw(drawable, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   draw(texture, quad, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   draw(drawable, transform)
    #   draw(texture, quad, transform)
    def self.draw(drawable, quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
      kx = nil, ky = (no_ky = true) && nil
    )
      if quad.is_a?(Math::Transform)
        ArgumentCount.refuse_after(2) unless no_x
        return draw_with_transform(drawable, nil, quad)
      end
      if x.is_a?(Math::Transform)
        ArgumentCount.refuse_after(3) unless no_y
        return draw_with_transform(drawable, transform_quad(quad), x)
      end

      placement = placement_after(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_ky)
      if quad.is_a?(Quad)
        raise TypeError, "wrong argument type #{drawable.class} (expected Lota::Graphics::Texture)" unless drawable.is_a?(Texture)

        return Native::Graphics.draw_quad(drawable.__send__(:native), quad.__send__(:native), placement)
      end

      case drawable
      when Texture then Native::Graphics.draw(drawable.__send__(:native), placement)
      when SpriteBatch then Native::Graphics.draw_sprite_batch(drawable.__send__(:native), placement)
      when TextBatch then Native::Graphics.draw_text_batch(drawable.__send__(:native), placement)
      when Mesh then Native::Graphics.draw_mesh(drawable.__send__(:native), placement)
      when ParticleSystem then Native::Graphics.draw_particle_system(drawable.__send__(:native), placement)
      when Video then Native::Graphics.draw_video(drawable.__send__(:native), placement)
      else raise TypeError, not_drawable(drawable)
      end
    end

    # The Quad a Transform follows, where luax_checkstandardtransform
    # reads the Transform after a Quad; +nil+ there is a missing quad, as
    # w_draw and w_drawLayer report it (wrap_Graphics.cpp:3278-3281 and
    # 3294-3296), and after anything else LÖVE reads a number where the
    # Transform is, and raises.
    private_class_method def self.transform_quad(quad)
      return quad if quad.is_a?(Quad)
      raise TypeError, "wrong argument type nil (expected Lota::Graphics::Quad)" if quad.nil?

      raise TypeError, "wrong argument type Lota::Math::Transform (expected Float or Integer)"
    end

    # w_draw placed by a Transform (wrap_Graphics.cpp:3266-3300 and
    # wrap_SpriteBatch.h:33-64), which luax_checkstandardtransform reads
    # in place of the numbers.
    private_class_method def self.draw_with_transform(drawable, quad, transform)
      if quad.is_a?(Quad)
        raise TypeError, "wrong argument type #{drawable.class} (expected Lota::Graphics::Texture)" unless drawable.is_a?(Texture)

        return Native::Graphics.draw_quad_with_transform(drawable.__send__(:native), quad.__send__(:native), transform.__send__(:native))
      end

      case drawable
      when Texture then Native::Graphics.draw_with_transform(drawable.__send__(:native), transform.__send__(:native))
      when SpriteBatch then Native::Graphics.draw_sprite_batch_with_transform(drawable.__send__(:native), transform.__send__(:native))
      when TextBatch then Native::Graphics.draw_text_batch_with_transform(drawable.__send__(:native), transform.__send__(:native))
      when Mesh then Native::Graphics.draw_mesh_with_transform(drawable.__send__(:native), transform.__send__(:native))
      when ParticleSystem then Native::Graphics.draw_particle_system_with_transform(drawable.__send__(:native), transform.__send__(:native))
      when Video then Native::Graphics.draw_video_with_transform(drawable.__send__(:native), transform.__send__(:native))
      else raise TypeError, not_drawable(drawable)
      end
    end

    # The message for a +drawable+ draw cannot draw.
    private_class_method def self.not_drawable(drawable)
      "wrong argument type #{drawable.class} " \
        "(expected Lota::Graphics::Texture, Lota::Graphics::SpriteBatch, Lota::Graphics::TextBatch, " \
        "Lota::Graphics::Mesh, Lota::Graphics::ParticleSystem, or Lota::Graphics::Video)"
    end

    # :call-seq:
    #   draw_layer(texture, layer, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   draw_layer(texture, layer, quad, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   draw_layer(texture, layer, transform)
    #   draw_layer(texture, layer, quad, transform)
    def self.draw_layer(texture, layer, quad = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil,
      ox = nil, oy = nil, kx = nil, ky = (no_ky = true) && nil
    )
      raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)
      layer = Lua.check_integer(layer) unless layer.is_a?(Integer)

      if quad.is_a?(Math::Transform)
        ArgumentCount.refuse_after(3) unless no_x
        return Native::Graphics.draw_layer_with_transform(texture.__send__(:native), layer, nil, quad.__send__(:native))
      end
      if x.is_a?(Math::Transform)
        ArgumentCount.refuse_after(4) unless no_y
        return Native::Graphics.draw_layer_with_transform(texture.__send__(:native), layer, transform_quad(quad).__send__(:native),
          x.__send__(:native))
      end

      Native::Graphics.draw_layer(texture.__send__(:native), layer, quad.is_a?(Quad) ? quad.__send__(:native) : nil,
        placement_after(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_ky))
    end

    # :call-seq:
    #   draw_instanced(mesh, instancecount, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   draw_instanced(mesh, instancecount, transform)
    def self.draw_instanced(mesh, instancecount, x = nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
      kx = nil, ky = nil
    )
      raise TypeError, "wrong argument type #{mesh.class} (expected Lota::Graphics::Mesh)" unless mesh.is_a?(Mesh)

      if x.is_a?(Math::Transform)
        ArgumentCount.refuse_after(3) unless no_y
        return Native::Graphics.draw_instanced(mesh.__send__(:native), instancecount, x.__send__(:native))
      end

      Native::Graphics.draw_instanced(mesh.__send__(:native), instancecount, standard_placement(x, y, r, sx, sy, ox, oy, kx, ky))
    end

    # :call-seq:
    #   draw_indirect(mesh, argsbuffer, argsindex, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   draw_indirect(mesh, argsbuffer, argsindex, transform)
    def self.draw_indirect(mesh, argsbuffer, argsindex, x = nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil,
      oy = nil, kx = nil, ky = nil
    )
      raise TypeError, "wrong argument type #{mesh.class} (expected Lota::Graphics::Mesh)" unless mesh.is_a?(Mesh)
      unless argsbuffer.is_a?(GraphicsBuffer)
        raise TypeError, "wrong argument type #{argsbuffer.class} (expected Lota::Graphics::GraphicsBuffer)"
      end

      if x.is_a?(Math::Transform)
        ArgumentCount.refuse_after(4) unless no_y
        return Native::Graphics.draw_indirect(mesh.__send__(:native), argsbuffer.__send__(:native), argsindex, x.__send__(:native))
      end

      Native::Graphics.draw_indirect(mesh.__send__(:native), argsbuffer.__send__(:native), argsindex,
        standard_placement(x, y, r, sx, sy, ox, oy, kx, ky))
    end

    def self.dispatch_threadgroups(shader, x, y = nil, z = nil)
      raise TypeError, "wrong argument type #{shader.class} (expected Lota::Graphics::Shader)" unless shader.is_a?(Shader)

      Native::Graphics.dispatch_threadgroups(shader.__send__(:native), x, y, z)
    end

    def self.dispatch_indirect(shader, argsbuffer, argsindex = nil)
      raise TypeError, "wrong argument type #{shader.class} (expected Lota::Graphics::Shader)" unless shader.is_a?(Shader)
      unless argsbuffer.is_a?(GraphicsBuffer)
        raise TypeError, "wrong argument type #{argsbuffer.class} (expected Lota::Graphics::GraphicsBuffer)"
      end

      Native::Graphics.dispatch_indirect(shader.__send__(:native), argsbuffer.__send__(:native), argsindex)
    end

    def self.draw_from_shader(source, count, instancecount = nil, *rest)
      if source.is_a?(GraphicsBuffer)
        ArgumentCount.check(rest.size + 3, 2..5) if rest.size > 2
        indexstart, texture = rest
        Native::Graphics.draw_from_shader_indexed(source.__send__(:native), count, instancecount,
          indexstart.nil? ? nil : Lua.check_number(indexstart), drawn_texture(texture))
      else
        ArgumentCount.check(rest.size + 3, 2..4) if rest.size > 1
        Native::Graphics.draw_from_shader_primitive(EnumName.of(source), count, instancecount, drawn_texture(rest.first))
      end
    end

    def self.draw_from_shader_indirect(source, argsbuffer, argsindex = nil, texture = nil)
      if source.is_a?(GraphicsBuffer)
        check_buffer(argsbuffer, "argsbuffer")
        Native::Graphics.draw_from_shader_indirect_indexed(source.__send__(:native), argsbuffer.__send__(:native), argsindex,
          drawn_texture(texture))
      else
        args = argsbuffer.is_a?(GraphicsBuffer) ? argsbuffer.__send__(:native) : argsbuffer
        Native::Graphics.draw_from_shader_indirect_primitive(EnumName.of(source), args, argsindex, drawn_texture(texture))
      end
    end

    # The engine's Texture of +texture+, or +nil+ for none.
    private_class_method def self.drawn_texture(texture)
      return if texture.nil?
      raise TypeError, "wrong argument type #{texture.class} (expected Lota::Graphics::Texture)" unless texture.is_a?(Texture)

      texture.__send__(:native)
    end

    def self.quad_index_buffer
      native = Native::Graphics.quad_index_buffer
      native && GraphicsBuffer.__send__(:from_native, native)
    end

    def self.width
      Native::Graphics.width
    end

    def self.height
      Native::Graphics.height
    end

    def self.dimensions
      Native::Graphics.dimensions
    end

    def self.dpi_scale
      Native::Graphics.dpi_scale
    end

    def self.pixel_width
      Native::Graphics.pixel_width
    end

    def self.pixel_height
      Native::Graphics.pixel_height
    end

    def self.pixel_dimensions
      Native::Graphics.pixel_dimensions
    end

    def self.font=(font)
      raise TypeError, "wrong argument type #{font.class} (expected Lota::Graphics::Font)" unless font.is_a?(Font)

      Native::Graphics.set_font(font.__send__(:native))
    end

    def self.font
      Font.__send__(:from_native, Native::Graphics.font)
    end

    def self.set_new_font(*, hinting: nil, dpiscale: nil, sdf: false)
      Deprecation.mark("Lota::Graphics.set_new_font", :function, :noreplacement,
        where: Deprecation.where(caller_locations(1, 1)))
      font = Font.new(*, hinting:, dpiscale:, sdf:)
      self.font = font
      font
    end

    # :call-seq:
    #   print(text, font = nil, x = 0, y = 0, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   print(text, font = nil, transform)
    def self.print(text, font = nil, x = (no_x = true) && nil, y = (no_y = true) && nil, r = nil, sx = nil, sy = nil, ox = nil, oy = nil,
      kx = nil, ky = (no_ky = true) && nil
    )
      if font.is_a?(Math::Transform)
        ArgumentCount.refuse_after(2) unless no_x
        return Native::Graphics.print_with_transform(colored_text(text, "Lota::Graphics.print"), nil, font.__send__(:native))
      elsif font.is_a?(Font) && x.is_a?(Math::Transform)
        ArgumentCount.refuse_after(3) unless no_y
        return Native::Graphics.print_with_transform(colored_text(text, "Lota::Graphics.print"), font.__send__(:native), x.__send__(:native))
      end

      unless font.is_a?(Font)
        raise ArgumentError, "wrong number of arguments (given 10 numbers, expected 0..9)" unless no_ky

        return Native::Graphics.print(colored_text(text, "Lota::Graphics.print"), nil,
          placement(number(font || 0), number(x || 0), y, r, sx, sy, ox, oy, kx))
      end

      Native::Graphics.print(colored_text(text, "Lota::Graphics.print"), font.__send__(:native), placement(number(x || 0), y || 0, r, sx, sy, ox, oy, kx, ky))
    end

    # :call-seq:
    #   printf(text, font = nil, x, y, limit, align = :left, r = 0, sx = 1, sy = sx, ox = 0, oy = 0, kx = 0, ky = 0)
    #   printf(text, font = nil, transform, limit, align = :left)
    def self.printf(text, font, x, y = nil, limit = (no_limit = true) && nil, align = (no_align = true) && nil, r = nil, sx = nil,
      sy = nil, ox = nil, oy = nil, kx = nil, ky = (no_ky = true) && nil
    )
      if font.is_a?(Math::Transform)
        ArgumentCount.refuse_after(4) unless no_limit
        return Native::Graphics.printf_with_transform(colored_text(text, "Lota::Graphics.printf"), nil, font.__send__(:native), number(x),
          alignment(y))
      elsif font.is_a?(Font) && x.is_a?(Math::Transform)
        ArgumentCount.refuse_after(5) unless no_align
        return Native::Graphics.printf_with_transform(colored_text(text, "Lota::Graphics.printf"), font.__send__(:native), x.__send__(:native),
          number(y), alignment(limit))
      end

      arguments = [x, y, limit, align, r, sx, sy, ox, oy, kx, ky]
      unless font.is_a?(Font)
        raise ArgumentError, "wrong number of arguments (given 12 after the text, expected 3..11)" unless no_ky

        arguments = [font, *arguments.first(10)]
        font = nil
      end
      x, y, limit, align, r, sx, sy, ox, oy, kx, ky = arguments
      Native::Graphics.printf(colored_text(text, "Lota::Graphics.printf"), font&.__send__(:native),
        placement(number(x), number(y), Lua.opt_number(r), Lua.opt_number(sx), Lua.opt_number(sy),
          Lua.opt_number(ox), Lua.opt_number(oy), Lua.opt_number(kx), Lua.opt_number(ky)),
        number(limit), alignment(align))
    end

    # +value+, a number LÖVE reads with luaL_checknumber, or TypeError. A
    # Integer or a Float, which a game passes, costs no further method call.
    private_class_method def self.number(value)
      return value if value.is_a?(Integer) || value.is_a?(Float)

      Lua.check_number(value)
    end

    # printf's alignment as the String the engine reads, or nil for its
    # default.
    private_class_method def self.alignment(value)
      case value
      when nil then nil
      when Symbol, String then EnumName.of(value)
      else raise TypeError, "wrong argument type #{value.class} for the alignment (expected Symbol)"
      end
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # luax_checkcoloredstring (src/modules/font/wrap_Font.cpp:33-76): text
    # as parts, each a String and the color it is drawn in, white until a
    # color comes before it, with alpha 1 when left out.
    # Lota::Graphics::Font#wrap reads text as print does. A color is read
    # as a table is for w_setColor, with +function+, Lota's name for the
    # function whose argument +text+ is, in the error.
    private_class_method def self.colored_text(text, function)
      # The String a game prints every frame needs no Arrays but the engine's.
      return [[text, 1.0, 1.0, 1.0, 1.0]] if text.is_a?(String)
      return colored_text([text], function) unless text.is_a?(Array)

      color = [1.0, 1.0, 1.0, 1.0] #: [Float | Integer, Float | Integer, Float | Integer, Float | Integer]
      parts = [] #: Array[[String, Float | Integer, Float | Integer, Float | Integer, Float | Integer]]
      text.each do |part|
        case part
        when Array then color = color_components(part, function) { |red, green, blue, alpha| [red, green, blue, alpha] }
        when String, Integer, Float then parts << [Lua.text(part), color[0], color[1], color[2], color[3]]
        else raise TypeError, "wrong argument type #{part.class} (expected String or Array)"
        end
      end
      parts
    end

    # The numbers of luax_checkstandardtransform
    # (src/modules/graphics/wrap_SpriteBatch.h:33-64) and w_printf, each
    # taking its default when +nil+: the vertical scale defaults to the
    # horizontal.
    private_class_method def self.placement(x, y, r, sx, sy, ox, oy, kx, ky)
      sx ||= 1
      [x, y, r || 0, sx, sy || sx, ox || 0, oy || 0, kx || 0, ky || 0]
    end

    # The placement luax_checkstandardtransform reads where it finds no
    # Transform: up to nine numbers, the position 0 when +nil+ or left
    # out. More than nine is an ArgumentError, as for any Ruby method.
    private_class_method def self.standard_placement(*numbers)
      raise ArgumentError, "wrong number of arguments (given #{numbers.size}, expected 0..9)" if numbers.size > 9

      x, y, r, sx, sy, ox, oy, kx, ky = numbers
      placement(x || 0, y || 0, r, sx, sy, ox, oy, kx, ky)
    end

    # The placement the numbers after a Quad give, or, when +quad+ is not
    # a Quad, the numbers from +quad+ on, as w_draw and
    # w_SpriteBatch_add_or_set read them (wrap_Graphics.cpp:3266-3284 and
    # wrap_SpriteBatch.cpp:36-44). A +nil+ in place of the quad, with a
    # number after it, is a missing quad, which LÖVE reports as a type
    # error; without a quad there are nine numbers, so +ky+ is one too many
    # unless +no_ky+, whether it was left out. The position is 0 when +nil+
    # or left out.
    private_class_method def self.placement_after(quad, x, y, r, sx, sy, ox, oy, kx, ky, no_ky)
      return placement(x || 0, y || 0, r, sx, sy, ox, oy, kx, ky) if quad.is_a?(Quad)

      raise TypeError, "wrong argument type nil (expected Lota::Graphics::Quad)" if quad.nil? && !x.nil?
      raise ArgumentError, "wrong number of arguments (given 10 numbers, expected 0..9)" unless no_ky

      placement(quad || 0, x || 0, y, r, sx, sy, ox, oy, kx)
    end

    # SPDX-SnippetEnd

    #--
    def self.default_filter=(filter)
      min, mag, anisotropy = ArgumentCount.written(filter, 1..3)
      anisotropy = Lua.opt_number(anisotropy, 1)
      Native::Graphics.set_default_filter(EnumName.of(min), mag && EnumName.of(mag), anisotropy)
    end

    def self.default_filter
      min, mag, anisotropy = Native::Graphics.default_filter
      [min.to_sym, mag.to_sym, anisotropy]
    end

    def self.default_mipmap_filter=(filter)
      mode, sharpness = ArgumentCount.written(filter, 1..2)
      sharpness = Lua.opt_number(sharpness, 0)
      Native::Graphics.set_default_mipmap_filter(mode && EnumName.of(mode), sharpness)
    end

    def self.default_mipmap_filter
      case Native::Graphics.default_mipmap_filter
      in [String => mode, Float => sharpness] then [mode.to_sym, sharpness]
      end
    end

    def self.background_color=(color)
      ArgumentCount.check(color.size, 3..4) if color.is_a?(::Array) && color.size > 4
      color_components(color, "Lota::Graphics.background_color=") do |red, green, blue, alpha|
        Native::Graphics.set_background_color(red, green, blue, alpha)
      end
    end

    def self.blend_mode=(mode)
      blend, alpha = ArgumentCount.written(mode, 1..2)
      Native::Graphics.set_blend_mode(EnumName.of(blend), alpha && EnumName.of(alpha))
    end

    def self.blend_mode
      blend, alpha = Native::Graphics.blend_mode
      [blend.to_sym, alpha.to_sym]
    end

    def self.blend_state=(state)
      values = Array(state)
      ArgumentCount.none_after(1, values.all?(&:nil?)) if values.first.nil?
      names = if values.first.nil? then [] #: Array[String]
      elsif [3, 6].include?(values.size) then values.map { |value| EnumName.of(value) }
      else raise ArgumentError, "wrong number of arguments (given #{values.size}, expected 3 or 6)"
      end
      Native::Graphics.set_blend_state(names)
    end

    def self.blend_state
      Native::Graphics.blend_state.map { |name| name&.to_sym } #: [Symbol?, Symbol?, Symbol?, Symbol?, Symbol?, Symbol?]
    end

    def self.canvas
      RenderTargets.read(Native::Graphics.canvas)
    end

    def self.color_mask=(mask)
      values = mask.is_a?(::Array) ? mask : [mask]
      ArgumentCount.check(values.size, 1..4) if values.size > 4
      r, g, b, a = values
      # The binding takes a nil for an argument left out, and LÖVE counts
      # the nil that a game writes (rule 46).
      raise TypeError, "wrong argument type NilClass (expected true or false)" if !r.nil? && values.include?(nil)

      ArgumentCount.none_after(1, values.all?(&:nil?)) if r.nil?

      Native::Graphics.set_color_mask(r, g, b, a)
    end

    def self.color_mask
      Native::Graphics.color_mask
    end

    def self.depth_mode=(mode)
      compare, write = ArgumentCount.several(mode, 1..2)
      Native::Graphics.set_depth_mode(compare && EnumName.of(compare), write)
    end

    def self.depth_mode
      compare, write = Native::Graphics.depth_mode
      [compare.to_sym, write]
    end

    def self.front_face_winding=(winding)
      Native::Graphics.set_front_face_winding(EnumName.of(winding))
    end

    def self.front_face_winding
      Native::Graphics.front_face_winding.to_sym
    end

    def self.shader=(shader)
      case shader
      when nil then Native::Graphics.set_shader
      when Shader then Native::Graphics.set_shader(shader.__send__(:native))
      else raise TypeError, "wrong argument type #{shader.class} (expected Lota::Graphics::Shader)"
      end
    end

    def self.shader
      native = Native::Graphics.shader
      native && Shader.__send__(:from_native, native)
    end

    def self.validate_shader(gles, first, second = nil, defines: nil, debugname: nil, write: nil)
      raise TypeError, "wrong argument type #{gles.class} (expected true or false)" unless [true, false].include?(gles)

      stages, pairs, name = Shader.__send__(:source, first, second, defines, debugname)
      Native::Graphics.validate_shader(gles, stages, name, pairs, write ? true : false)
    end

    def self.line_join=(join)
      Native::Graphics.set_line_join(EnumName.of(join))
    end

    def self.line_join
      Native::Graphics.line_join.to_sym
    end

    def self.mesh_cull_mode=(mode)
      Native::Graphics.set_mesh_cull_mode(EnumName.of(mode))
    end

    def self.mesh_cull_mode
      Native::Graphics.mesh_cull_mode.to_sym
    end

    def self.point_size=(size)
      Native::Graphics.set_point_size(size)
    end

    def self.point_size
      Native::Graphics.point_size
    end

    def self.scissor=(rect)
      sides = Array(rect)
      if sides.empty? || (sides.size == 4 && sides.all?(&:nil?))
        Native::Graphics.reset_scissor
        return
      end

      raise ArgumentError, "wrong number of arguments (given #{sides.size}, expected 4)" unless sides.size == 4

      Native::Graphics.set_scissor(number(sides.fetch(0)), number(sides.fetch(1)), number(sides.fetch(2)),
        number(sides.fetch(3)))
    end

    def self.scissor
      Native::Graphics.scissor #: [Float, Float, Float, Float] | []
    end

    def self.intersect_scissor(x, y, width, height)
      Native::Graphics.intersect_scissor(x, y, width, height)
    end

    def self.stack_depth
      Native::Graphics.stack_depth
    end

    def self.stencil_state=(state)
      values = ArgumentCount.written(state, 1..5)
      action, compare, value, read_mask, write_mask = values
      raise TypeError, "wrong argument type NilClass (expected Symbol)" if action.nil? && compare.nil? && values.size > 1

      Native::Graphics.set_stencil_state(action && EnumName.of(action), compare && EnumName.of(compare),
        Lua.opt_integer(value, 0), Lua.opt_number(read_mask), Lua.opt_number(write_mask))
    end

    def self.stencil_state
      action, compare, value, read_mask, write_mask = Native::Graphics.stencil_state
      [action.to_sym, compare.to_sym, value, read_mask, write_mask]
    end

    def self.stencil_mode=(mode)
      values = ArgumentCount.written(mode, 1..2)
      name, value = values
      raise TypeError, "wrong argument type NilClass (expected Symbol)" if name.nil? && value.nil? && values.size > 1

      Native::Graphics.set_stencil_mode(name && EnumName.of(name), Lua.opt_integer(value))
    end

    def self.stencil_mode
      mode, value = Native::Graphics.stencil_mode
      [mode.to_sym, value]
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.stencil(action = nil, value = nil, keepvalues = nil)
      Deprecation.mark("Lota::Graphics.stencil", :function, :replaced, "Lota::Graphics.stencil_mode= or stencil_state=",
        where: Deprecation.where(caller_locations(1, 1)))
      action = :replace if action.nil?
      clear(false, true, false) unless keepvalues
      value = 1 if value.nil?
      state = stencil_state
      mask = color_mask
      self.stencil_state = action, :always, value
      self.color_mask = false
      begin
        yield
      ensure
        self.stencil_state = state
        self.color_mask = mask
      end
    end

    def self.stencil_test=(test)
      Deprecation.mark("Lota::Graphics.stencil_test=", :function, :replaced,
        "Lota::Graphics.stencil_mode= or stencil_state=", where: Deprecation.where(caller_locations(1, 1)))
      mode, value = ArgumentCount.written(test, 1..2)
      ArgumentCount.none_after(1, value.nil?) if mode.nil?
      self.stencil_state = mode.nil? ? nil : [:keep, mode, value].compact
    end

    def self.stencil_test
      Deprecation.mark("Lota::Graphics.stencil_test", :function, :replaced, "Lota::Graphics.stencil_mode or stencil_state",
        where: Deprecation.where(caller_locations(1, 1)))
      _, mode, value = stencil_state
      [mode, value]
    end

    # SPDX-SnippetEnd

    #--
    def self.gamma_correct?
      Native::Graphics.gamma_correct?
    end

    def self.low_power_preferred?
      Native::Graphics.low_power_preferred?
    end

    def self.wireframe=(enable)
      Native::Graphics.set_wireframe(enable)
    end

    def self.wireframe?
      Native::Graphics.wireframe?
    end

    def self.renderer_info
      Native::Graphics.renderer_info
    end

    def self.stats
      Stats.new(**Native::Graphics.stats)
    end

    def self.supported
      Supported.new(**Native::Graphics.supported)
    end

    def self.system_limits
      SystemLimits.new(**Native::Graphics.system_limits)
    end

    def self.texture_formats(canvas:, computewrite: false, shaderatomics: false, readable: nil)
      boolean!(:canvas, canvas)
      boolean!(:readable, readable) unless readable.nil?
      formats = Native::Graphics.texture_formats(canvas, computewrite ? true : false, shaderatomics ? true : false,
        readable)
      TextureFormats.new(**formats)
    end

    def self.canvas_formats(readable = nil)
      Deprecation.mark("Lota::Graphics.canvas_formats", :function, :replaced, "Lota::Graphics.texture_formats",
        where: Deprecation.where(caller_locations(1, 1)))
      flag = if readable == true then true
      elsif readable == false then false
      end
      formats = Native::Graphics.canvas_formats(flag)
      CanvasFormats.new(**formats)
    end

    def self.image_formats
      Deprecation.mark("Lota::Graphics.image_formats", :function, :replaced, "Lota::Graphics.texture_formats",
        where: Deprecation.where(caller_locations(1, 1)))
      ImageFormats.new(**Native::Graphics.image_formats)
    end

    # luax_checkboolflag and luax_checkboolean (src/common/runtime.cpp):
    # +value+ must be +true+ or +false+, where luax_boolflag would take
    # any value's truthiness.
    private_class_method def self.boolean!(name, value)
      return if [true, false].include?(value)

      raise TypeError, "wrong argument type #{value.class} for #{name} (expected true or false)"
    end

    def self.texture_types
      TextureTypes.new(**Native::Graphics.texture_types)
    end

    def self.flush_batch
      Native::Graphics.flush_batch
    end

    # What Lota::Graphics.capture_screenshot's TypeError says it takes, as
    # w_captureScreenshot's says "function, string, or Channel".
    SCREENSHOT_TARGETS = "expected String, Lota::Thread::Channel, or an object that answers call"
    private_constant :SCREENSHOT_TARGETS

    def self.capture_screenshot(target = nil, &block)
      raise ArgumentError, "wrong number of arguments (given 1 and a block, expected 1 or a block)" if target && block

      callable = block || target
      case callable
      when String, Integer, Float then Native::Graphics.capture_screenshot_to_file(callable)
      when Lota::Thread::Channel then capture_screenshot { |image_data| callable.push(image_data) }
      when nil then raise TypeError, "wrong argument type NilClass (#{SCREENSHOT_TARGETS})"
      else
        raise TypeError, "wrong argument type #{callable.class} (#{SCREENSHOT_TARGETS})" unless callable.respond_to?(:call)

        receiver = callable #: ::Object & _Callable
        Native::Graphics.capture_screenshot(-> (image) { receiver.call(Lota::Image::ImageData.__send__(:from_native, image)) })
      end
    end

    def self.points(*points)
      rows = points.first
      return Native::Graphics.points_with_colors(rows) if points.size == 1 && rows.is_a?(Array) && rows.first.is_a?(Array)

      Native::Graphics.points(coordinates(points))
    end

    def self.polygon(mode, *vertices)
      Native::Graphics.polygon(EnumName.of(mode), coordinates(vertices))
    end

    # The coordinates in +values+, given as numbers or as one Array of
    # them, as w_points and w_polygon read a single table argument in
    # place of the numbers.
    private_class_method def self.coordinates(values)
      first = values.first
      return first if values.size == 1 && first.is_a?(Array)

      values.map { |value| number(value) }
    end
  end
end
