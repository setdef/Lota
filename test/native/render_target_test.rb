# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../lovetest/lovetest_helper"

module Lota
  # The forms of love.graphics.setCanvas (wrap_Graphics.cpp:287-393),
  # readbackTexture (lines 2432-2470), draw with a Transform, drawLayer
  # (lines 3302-3334), and Texture:replacePixels (wrap_Texture.cpp:375-428),
  # beyond what Lövetest's tests for them check
  # (test/lovetest/tests/graphics.rb).
  class RenderTargetTest < Minitest::Test
    Graphics = Lota::Graphics
    RED = [1.0, 0.0, 0.0, 1.0].freeze
    GREEN = [0.0, 1.0, 0.0, 1.0].freeze
    CLEAR = [0.0, 0.0, 0.0, 0.0].freeze

    def setup
      EngineHelper.open_window
      Graphics.color = 1, 1, 1, 1
    end

    def teardown
      Graphics.set_canvas
      Graphics.stencil_state = nil
      Graphics.color = 1, 1, 1, 1
    end

    def pixel(texture, *readback)
      Graphics.readback_texture(texture, *readback).pixel(0, 0)
    end

    def test_clear_fills_every_canvas_set_together
      first = Graphics::Canvas.new(2, 2)
      second = Graphics::Canvas.new(2, 2)
      Graphics.set_canvas(first, second)
      Graphics.clear(1, 0, 0, 1)
      Graphics.set_canvas([first, second], depth: true)
      Graphics.clear(0, 1, 0, 1)
      Graphics.set_canvas

      assert_equal [GREEN, GREEN], [pixel(first), pixel(second)]
    end

    def test_canvas_writes_several_canvases_as_set_canvas
      first = Graphics::Canvas.new(2, 2)
      second = Graphics::Canvas.new(2, 2)
      Graphics.canvas = first, second
      Graphics.clear(1, 0, 0, 1)
      Graphics.canvas = nil

      assert_equal [RED, RED], [pixel(first), pixel(second)]
      assert_empty Graphics.canvas
    end

    def test_a_number_after_a_canvas_is_its_mipmap
      canvas = Graphics::Canvas.new(4, 4, mipmaps: :manual)
      Graphics.set_canvas(canvas, 2)
      Graphics.clear(1, 0, 0, 1)
      Graphics.set_canvas

      assert_equal [CLEAR, RED], [pixel(canvas), pixel(canvas, nil, 2)]
    end

    def test_a_layered_canvas_takes_its_layer
      canvas = Graphics::Canvas.new(2, 2, 3)
      Graphics.set_canvas(canvas, 2)
      Graphics.clear(1, 0, 0, 1)
      Graphics.set_canvas

      assert_equal [CLEAR, RED], [pixel(canvas, 1), pixel(canvas, 2)]
    end

    def test_a_layered_canvas_needs_the_table_of_tables_with_options
      canvas = Graphics::Canvas.new(2, 2, 3)
      error = assert_raises(RuntimeError) { Graphics.set_canvas(canvas, stencil: true) }

      assert_equal "Non-2D textures must use the table-of-tables variant of setCanvas.", error.message
    end

    def test_only_the_first_of_several_targets_may_be_layered
      flat = Graphics::Canvas.new(2, 2)
      error = assert_raises(RuntimeError) { Graphics.set_canvas(flat, Graphics::Canvas.new(2, 2, 2)) }

      assert_equal "This variant of setCanvas only supports 2D texture types.", error.message
    end

    # setCanvas's table of tables: each target an Array of its texture and
    # a Hash of its layer, face, and mipmap (rule 10 of
    # doc/contributors/design/translation.md).
    def test_targets_with_their_layer_and_mipmap
      layers = Graphics::Canvas.new(2, 2, 3)
      flat = Graphics::Canvas.new(4, 4, mipmaps: :manual)
      Graphics.set_canvas([[layers, layer: 3], [flat, mipmap: 2]])
      Graphics.clear(1, 0, 0, 1)
      Graphics.set_canvas

      assert_equal [CLEAR, RED], [pixel(layers, 1), pixel(layers, 3)]
      assert_equal [CLEAR, RED], [pixel(flat), pixel(flat, nil, 2)]
    end

    def test_a_layered_target_needs_its_layer
      layers = Graphics::Canvas.new(2, 2, 3)
      error = assert_raises(ArgumentError) { Graphics.set_canvas([[layers, mipmap: 1]]) }

      assert_equal "expected integer field 'layer' in table", error.message
    end

    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    # A table with a depthstencil and no canvases sets that target alone
    # (wrap_Graphics.cpp:296-375, by getFirstTarget, Graphics.h:415-418),
    # and getCanvas returns nil whenever no canvas is set (lines 404-413).
    def test_a_depth_stencil_target_alone_is_drawn_to_and_is_no_canvas
      stencil = Graphics::Canvas.new(4, 4, format: :stencil8)
      Graphics.set_canvas(depthstencil: stencil)

      assert_equal [[], true], [Graphics.canvas, !Native::Graphics.canvas[2].nil?]
      Graphics.set_canvas(depth: true)

      assert_nil Native::Graphics.canvas[2]
    end

    # SPDX-SnippetEnd

    def test_a_depth_stencil_target_takes_its_options_too
      canvas = Graphics::Canvas.new(4, 4)
      stencil = Graphics::Canvas.new(4, 4, format: :stencil8)
      Graphics.set_canvas([[canvas]], depthstencil: [stencil, mipmap: 1])

      assert_equal [[[canvas, { mipmap: 1 }], { depthstencil: [stencil, { mipmap: 1 }] }]], Graphics.canvas
    end

    # Draws a triangle over the whole canvas in each of two layers, the
    # vertex shader choosing the layer by the instance, red in the first and
    # green in the second.
    LAYERED = <<~GLSL
      #pragma language glsl4
      varying vec4 layercolor;
      #ifdef VERTEX
      vec4 position(mat4 transform, vec4 vertex) {
        gl_Layer = gl_InstanceID;
        layercolor = gl_InstanceID == 0 ? vec4(1.0, 0.0, 0.0, 1.0) : vec4(0.0, 1.0, 0.0, 1.0);
        return transform * vertex;
      }
      #endif
      #ifdef PIXEL
      vec4 effect(vec4 color, Image tex, vec2 texcoord, vec2 pixcoord) { return layercolor; }
      #endif
    GLSL

    def draw_layered
      Graphics.shader = Graphics::Shader.new(LAYERED)
      Graphics.draw_instanced(Graphics::Mesh.new([[0, 0], [8, 0], [0, 8]], :triangles), 2)
    ensure
      Graphics.shader = nil
    end

    def test_a_shader_chooses_the_layer_with_shaderlayer
      skip "the renderer cannot draw to several layers at once" unless Graphics.supported.shaderlayer
      skip "a vertex shader writes gl_Layer only in GLSL 4" unless Graphics.supported.glsl4

      { [2, 2, 2] => {}, [2, 2] => { type: :cube } }.each do |size, settings|
        canvas = Graphics::Canvas.new(*size, **settings)
        [canvas, [[canvas, { mipmap: 1 }]]].each do |targets|
          Graphics.set_canvas(targets, shaderlayer: true)
          Graphics.clear(0, 0, 0, 0)
          draw_layered
          Graphics.set_canvas

          assert_equal [RED, GREEN], [pixel(canvas, 1), pixel(canvas, 2)], settings.inspect
        end
      end
    end

    # luax_checkunsetflag's error, and checkRenderTarget's
    # (wrap_Graphics.cpp:264-272).
    def test_shaderlayer_takes_no_layer_and_no_volume_texture
      layers = Graphics::Canvas.new(2, 2, 2)
      volume = Graphics::Canvas.new(2, 2, 2, type: :volume)

      layer = assert_raises(ArgumentError) { Graphics.set_canvas([[layers, { layer: 1 }]], shaderlayer: true) }
      assert_equal "expected field 'layer' to be unset in table", layer.message
      whole = assert_raises(RuntimeError) { Graphics.set_canvas([[volume, {}]], shaderlayer: true) }
      assert_equal "can only bind single layer of volume texture", whole.message
    end

    # validateDrawState (Shader.cpp:972-986) refuses a draw where only one of
    # the canvases and the shader uses layers.
    def test_drawing_with_shaderlayer_needs_a_shader_that_writes_the_layer
      skip "the renderer cannot draw to several layers at once" unless Graphics.supported.shaderlayer

      Graphics.set_canvas(Graphics::Canvas.new(2, 2, 2), shaderlayer: true)
      error = assert_raises(RuntimeError) { Graphics.rectangle(:fill, 0, 0, 1, 1) }

      assert_match(/\ABoth the gl_Layer variable must be written to/, error.message)
    end

    def test_canvas_returns_shaderlayer_with_the_targets
      skip "the renderer cannot draw to several layers at once" unless Graphics.supported.shaderlayer

      canvas = Graphics::Canvas.new(2, 2)
      Graphics.set_canvas(canvas, shaderlayer: true)

      assert_equal [[[canvas, { mipmap: 1 }], { shaderlayer: true }]], Graphics.canvas
    end

    # getCanvas returns each 2D canvas at its first mipmap as a value of its
    # own, and every other set of targets as one table, so Lota returns an
    # Array of them either way (rule 4 of doc/contributors/design/translation.md).
    def test_canvas_returns_what_love_returns_as_an_array
      first = Graphics::Canvas.new(2, 2)
      second = Graphics::Canvas.new(2, 2)
      layers = Graphics::Canvas.new(2, 2, 3)

      Graphics.set_canvas(first, second)
      assert_equal [first, second], Graphics.canvas
      Graphics.set_canvas(layers, 2)
      assert_equal [[[layers, { layer: 2, mipmap: 1 }]]], Graphics.canvas
      Graphics.set_canvas
      assert_equal [], Graphics.canvas
    end

    # love.graphics.setCanvas(love.graphics.getCanvas()) sets the same targets
    # again, whichever of its forms getCanvas returns.
    def test_what_canvas_returns_sets_the_same_targets_again
      first = Graphics::Canvas.new(4, 4, mipmaps: :manual)
      second = Graphics::Canvas.new(4, 4)
      cube = Graphics::Canvas.new(4, 4, type: :cube)
      stencil = Graphics::Canvas.new(4, 4, format: :stencil8)
      [
        -> { Graphics.set_canvas },
        -> { Graphics.set_canvas(first, second) },
        -> { Graphics.set_canvas(Graphics::Canvas.new(2, 2, 3), 2) },
        -> { Graphics.set_canvas([[cube, { face: 3 }]]) },
        -> { Graphics.set_canvas([[first, { mipmap: 1 }], [second]], depthstencil: stencil) },
      ].each do |set|
        set.call
        targets = Graphics.canvas
        Graphics.canvas = nil
        Graphics.canvas = targets

        assert_equal targets, Graphics.canvas
      end
    end

    def test_the_options_after_the_targets_are_set_canvas_keywords
      canvas = Graphics::Canvas.new(4, 4)
      Graphics.set_canvas([canvas, { stencil: true }])
      Graphics.stencil_state = :replace, :always, 1

      error = assert_raises(ArgumentError) { Graphics.set_canvas([canvas, { mipmap: 1 }]) }
      assert_equal "unknown keyword: :mipmap", error.message
    ensure
      Graphics.stencil_state = nil
    end

    def test_a_target_that_is_not_a_texture_raises
      error = assert_raises(TypeError) { Graphics.set_canvas(:screen) }

      assert_equal "wrong argument type Symbol (expected Lota::Graphics::Texture)", error.message
    end

    def test_a_stencil_into_a_canvas_needs_a_stencil_buffer
      canvas = Graphics::Canvas.new(4, 4)
      Graphics.set_canvas(canvas)
      error = assert_raises(RuntimeError) { Graphics.stencil_state = :replace, :always, 1 }

      assert_match(/\ADrawing to the stencil buffer with a Canvas active requires/, error.message)
    end

    # w_setStencilState reads the value with luaL_optinteger
    # (wrap_Graphics.cpp:685), which LuaJIT cuts toward 0.
    def test_a_stencil_value_is_cut_to_a_whole_number
      Graphics.set_canvas(Graphics::Canvas.new(4, 4), stencil: true)
      Graphics.stencil_state = :replace, :always, 1.9

      assert_equal 1, Graphics.stencil_state[2]
    end

    def test_a_stencil_buffer_masks_drawing
      [{ stencil: true }, { depthstencil: true }, { depthstencil: Graphics::Canvas.new(4, 4, format: :stencil8) }]
        .each do |options|
        canvas = Graphics::Canvas.new(4, 4)
        Graphics.set_canvas(canvas, **options)
        Graphics.clear(0, 0, 0, 1)
        Graphics.stencil_state = :replace, :always, 1
        Graphics.rectangle(:fill, 0, 0, 2, 4)
        Graphics.stencil_state = :keep, :greater, 0
        Graphics.color = 1, 0, 0, 1
        Graphics.rectangle(:fill, 0, 0, 4, 4)
        Graphics.color = 1, 1, 1, 1
        Graphics.stencil_state = nil
        Graphics.set_canvas
        pixels = Graphics.readback_texture(canvas)

        assert_equal [RED, [0.0, 0.0, 0.0, 1.0]], [pixels.pixel(0, 0), pixels.pixel(3, 0)], options.inspect
      end
    end

    def test_readback_reads_a_rectangle
      canvas = Graphics::Canvas.new(4, 4)
      canvas.render_to do
        Graphics.clear(0, 1, 0, 1)
        Graphics.color = 1, 0, 0, 1
        Graphics.rectangle(:fill, 2, 2, 2, 2)
      end
      part = Graphics.readback_texture(canvas, nil, nil, 2, 2, 2, 1)

      assert_equal [[2, 1], RED], [part.dimensions, part.pixel(0, 0)]
    end

    def test_readback_reads_into_an_image_data_given
      canvas = Graphics::Canvas.new(2, 2)
      canvas.render_to { Graphics.clear(1, 0, 0, 1) }
      dest = Lota::Image::ImageData.new(4, 4)

      assert_same dest, Graphics.readback_texture(canvas, nil, nil, 0, 0, 2, 2, dest, 2, 2)
      assert_equal [CLEAR, RED], [dest.pixel(0, 0), dest.pixel(3, 3)]
    end

    # LÖVE's checks of the ImageData it reads into, which Lota makes itself
    # for one wider than the rectangle (GraphicsReadback.cpp:101-111).
    def test_readback_refuses_an_image_data_given_that_cannot_take_the_rectangle
      canvas = Graphics::Canvas.new(2, 2)
      wrong_format = Lota::Image::ImageData.new(4, 4, :rgba16)
      errors = [[wrong_format, 0, 0], [Lota::Image::ImageData.new(4, 4), -1, 0], [Lota::Image::ImageData.new(4, 4), 3, 0]]
        .map do |dest, destx, desty|
        assert_raises(RuntimeError) { Graphics.readback_texture(canvas, nil, nil, 0, 0, 2, 2, dest, destx, desty) }.message
      end

      assert_equal [
        "Destination ImageData pixel format must match the source Texture's format.",
        "Invalid destination ImageData x/y coordinates.",
        "The specified rectangle does not fit within the destination ImageData's dimensions.",
  ], errors
    end

    def test_readback_of_a_2d_texture_takes_no_slice_but_a_number
      error = assert_raises(TypeError) { Graphics.readback_texture(Graphics::Canvas.new(2, 2), :first) }

      assert_equal "wrong argument type Symbol for slice (expected Integer or nil)", error.message
    end

    def test_replace_pixels_at_a_position
      canvas = Graphics::Canvas.new(4, 4)
      red = Lota::Image::ImageData.new(2, 2)
      red.map_pixel { [1, 0, 0, 1] }
      canvas.replace_pixels(red, nil, nil, 2, 2)
      pixels = Graphics.readback_texture(canvas)

      assert_equal [CLEAR, RED], [pixels.pixel(0, 0), pixels.pixel(3, 3)]
      assert_raises(TypeError) { canvas.replace_pixels(:red) }
    end

    def test_draw_places_by_a_transform
      source = Graphics::Canvas.new(2, 2)
      source.render_to { Graphics.clear(1, 0, 0, 1) }
      transform = Lota::Math::Transform.new.translate(2, 2)
      target = Graphics::Canvas.new(4, 4)
      target.render_to { Graphics.draw(source, transform) }
      quad_target = Graphics::Canvas.new(4, 4)
      quad_target.render_to { Graphics.draw(source, Graphics::Quad.new(0, 0, 1, 1, source), transform) }

      assert_equal [CLEAR, RED], [Graphics.readback_texture(target).pixel(1, 1), Graphics.readback_texture(target).pixel(3, 3)]
      assert_equal [CLEAR, RED], [Graphics.readback_texture(quad_target).pixel(3, 3), Graphics.readback_texture(quad_target).pixel(2, 2)]
    end

    def test_draw_layer_draws_the_layer_it_names
      array = Graphics::Canvas.new(2, 2, 2)
      Graphics.set_canvas(array, 2)
      Graphics.clear(1, 0, 0, 1)
      Graphics.set_canvas
      target = Graphics::Canvas.new(4, 4)
      target.render_to do
        Graphics.draw_layer(array, 1, 0, 0)
        Graphics.draw_layer(array, 2, Lota::Math::Transform.new.translate(2, 2))
        Graphics.draw_layer(array, 2, Graphics::Quad.new(0, 0, 1, 1, array), 0, 2)
      end
      pixels = Graphics.readback_texture(target)

      assert_equal [CLEAR, RED, RED, CLEAR], [pixels.pixel(0, 0), pixels.pixel(3, 3), pixels.pixel(0, 2), pixels.pixel(1, 3)]
    end

    def test_draw_layer_raises_for_a_missing_quad_or_layer
      array = Graphics::Canvas.new(2, 2, 2)

      assert_raises(TypeError) { Graphics.draw_layer(array, 1, nil, 0) }
      assert_raises(TypeError) { Graphics.draw_layer(array, :first) }
    end

    def test_filters_and_wraps_raise_for_unknown_modes
      canvas = Graphics::Canvas.new(2, 2)

      assert_raises(ArgumentError) { canvas.filter = :blurry }
      assert_raises(ArgumentError) { canvas.wrap = :around }
      assert_raises(ArgumentError) { canvas.mipmap_filter = :sometimes }
      assert_raises(ArgumentError) { canvas.depth_sample_mode = :maybe }
    end

    # LÖVE names the filter of a texture that does not use its mipmaps
    # "none", though its comment says it returns nil (wrap_Texture.cpp:
    # 213-226).
    def test_mipmap_filter_nil_stops_using_mipmaps
      canvas = Graphics::Canvas.new(4, 4, mipmaps: :auto)
      canvas.mipmap_filter = nil

      assert_equal [:none, 0.0], canvas.mipmap_filter
    end

    # A plain canvas after a list of one with its options is a target too.
    def test_a_canvas_beside_a_table_of_targets_is_a_target
      first = Graphics::Canvas.new(2, 2)
      second = Graphics::Canvas.new(2, 2)
      Graphics.set_canvas([[first], second])
      Graphics.clear(0, 1, 0, 1)
      Graphics.set_canvas

      assert_equal [GREEN, GREEN], [pixel(first), pixel(second)]
    end

    def test_clear_takes_a_stencil_and_a_depth_after_its_color
      canvas = Graphics::Canvas.new(2, 2)
      Graphics.set_canvas(canvas, stencil: true)
      Graphics.clear(0, 0, 1, nil, 1)
      Graphics.stencil_test = :equal, 1
      Graphics.color = 1, 0, 0, 1
      Graphics.rectangle(:fill, 0, 0, 2, 2)
      Graphics.stencil_state = nil
      Graphics.set_canvas

      assert_equal RED, pixel(canvas)
    end
  end

  # test_readback_reads_a_rectangle draws in red and ends, and every drawing
  # after it draws in red too unless something puts the color back.
  # RenderTargetTest does after each test, so a suite that runs after it and
  # draws without setting a color draws in white. Without that, this fails
  # with a red square.
  class RenderTargetColorTest < Minitest::Test
    def test_a_render_target_test_leaves_the_color_white_for_the_tests_after_it
      EngineHelper.open_window

      assert_predicate RenderTargetTest.new("test_readback_reads_a_rectangle").run, :passed?

      canvas = Lota::Graphics::Canvas.new(2, 2)
      canvas.render_to do
        Lota::Graphics.clear(0, 0, 0, 1)
        Lota::Graphics.rectangle(:fill, 0, 0, 2, 2)
      end

      assert_equal [1.0, 1.0, 1.0, 1.0], Lota::Graphics.readback_texture(canvas).pixel(0, 0)
    ensure
      Lota::Graphics.color = 1, 1, 1, 1
    end
  end
end
