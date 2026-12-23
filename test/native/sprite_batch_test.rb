# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# Lota::Graphics::SpriteBatch, Lota::Graphics::Quad, and drawing through
# them, beyond what Lövetest's tests for them check
# (test/lovetest/tests/graphics.rb): the forms w_newQuad chooses between
# (wrap_Graphics.cpp:1356-1401), the defaults and errors of
# w_newSpriteBatch (lines 1459-1481) and of SpriteBatch's methods
# (wrap_SpriteBatch.cpp and SpriteBatch.cpp), and how w_draw tells a quad
# from a missing one (wrap_Graphics.cpp:3266-3284).
class SpriteBatchTest < Minitest::Test
  def setup
    EngineHelper.open_window
    Lota::Graphics.color = 1, 1, 1, 1
  end

  def texture
    @texture ||= Lota::Graphics::Canvas.new(8, 4)
  end

  def test_a_quad_takes_its_textures_size_or_numbers_and_a_layer_counted_from_1
    assert_equal [8.0, 4.0], Lota::Graphics::Quad.new(0, 0, 1, 1, texture).texture_dimensions
    assert_equal [16.0, 32.0], Lota::Graphics::Quad.new(0, 0, 1, 1, 16, 32).texture_dimensions
    assert_equal 1, Lota::Graphics::Quad.new(0, 0, 1, 1, texture).layer
    assert_equal 3, Lota::Graphics::Quad.new(0, 0, 1, 1, 3, texture).layer
    with_layer = Lota::Graphics::Quad.new(1, 2, 3, 4, 2, 16, 32)

    assert_equal [2, [16.0, 32.0], [1.0, 2.0, 3.0, 4.0]], [
      with_layer.layer,
      with_layer.texture_dimensions,
      with_layer.viewport,
]
  end

  # w_Quad_setViewport keeps the texture's size unless given one.
  def test_a_quads_viewport_moves_within_the_same_texture_unless_given_another
    quad = Lota::Graphics::Quad.new(0, 0, 1, 1, texture)
    quad.viewport = 2, 1, 4, 2

    assert_equal [[2.0, 1.0, 4.0, 2.0], [8.0, 4.0]], [quad.viewport, quad.texture_dimensions]

    quad.viewport = [0, 0, 1, 1, 64, 64]

    assert_equal [64.0, 64.0], quad.texture_dimensions
    assert_raises(ArgumentError) { quad.viewport = 0, 0, 1, 1, 64 }
    assert_raises(ArgumentError) { Lota::Graphics::Quad.new(0, 0, 1, 1, 64) }
  end

  # A batch holds 1000 sprites unless told otherwise, and doubles when a
  # sprite is added to a full one (SpriteBatch.cpp, add).
  def test_a_batch_grows_when_a_sprite_is_added_to_a_full_one
    assert_equal 1000, Lota::Graphics::SpriteBatch.new(texture).buffer_size
    batch = Lota::Graphics::SpriteBatch.new(texture, 2, :static)
    ids = Array.new(3) { |n| batch.add(n, 0) }

    assert_equal [[1, 2, 3], 3, 4], [ids, batch.count, batch.buffer_size]
  end

  def test_a_batch_raises_loves_errors
    batch = Lota::Graphics::SpriteBatch.new(texture, 10)
    usage = assert_raises(ArgumentError) { Lota::Graphics::SpriteBatch.new(texture, 10, :often) }
    index = assert_raises(RuntimeError) { batch.set(11, 0, 0) }
    range = assert_raises(RuntimeError) { batch.draw_range = 1, 0 }

    assert_match(/\AInvalid usage hint 'often', expected one of: /, usage.message)
    assert_equal "Invalid sprite index: 11", index.message
    assert_equal "Invalid draw range.", range.message
    assert_raises(TypeError) { Lota::Graphics::SpriteBatch.new(:texture) }
    assert_raises(TypeError) { batch.texture = :texture }
  end

  # SpriteBatch:getDrawRange returns nothing until a range is set, which
  # rule 4 makes an empty Array, and setDrawRange with no arguments, which
  # Lota writes as nil, unsets it.
  def test_a_draw_range_is_empty_until_set_and_after_it_is_unset
    batch = Lota::Graphics::SpriteBatch.new(texture)

    assert_empty batch.draw_range
    batch.draw_range = 3, 4

    assert_equal [3, 4], batch.draw_range
    batch.draw_range = nil

    assert_empty batch.draw_range
  end

  def test_a_batch_color_has_alpha_1_unless_given
    batch = Lota::Graphics::SpriteBatch.new(texture)
    batch.color = 1, 0, 0

    assert_equal [1.0, 0.0, 0.0, 1.0], batch.color
  end

  # w_SpriteBatch_setColor reads a table as w_setColor does
  # (wrap_SpriteBatch.cpp:154-179).
  def test_a_batch_color_reads_four_elements_and_ignores_the_rest
    batch = Lota::Graphics::SpriteBatch.new(texture)
    batch.color = 1, 0, 0, 0.5, 9, "ignored"

    assert_equal [1.0, 0.0, 0.0, 0.5], batch.color
  end

  def test_a_batch_color_with_fewer_than_three_elements_raises_loves_error
    batch = Lota::Graphics::SpriteBatch.new(texture)
    two = assert_raises(TypeError) { batch.color = 1, 0 }
    alpha = assert_raises(TypeError) { batch.color = 1, 0, 0, "clear" }

    assert_equal "bad argument #-2 to 'Lota::Graphics::SpriteBatch#color=' (number expected, got nil)", two.message
    assert_equal "bad argument #-1 to 'Lota::Graphics::SpriteBatch#color=' (number expected, got string)", alpha.message
  end

  # nil where the quad would be is a missing quad when a number follows
  # it, as in LÖVE, and otherwise the drawable's position, 0. A quad draws
  # only a texture, and nine numbers are all a placement has.
  def test_draw_tells_a_quad_from_a_missing_one
    batch = Lota::Graphics::SpriteBatch.new(texture)
    quad = Lota::Graphics::Quad.new(0, 0, 1, 1, texture)
    missing = assert_raises(TypeError) { Lota::Graphics.draw(texture, nil, 5) }
    batch_quad = assert_raises(TypeError) { Lota::Graphics.draw(batch, quad) }

    assert_equal "wrong argument type nil (expected Lota::Graphics::Quad)", missing.message
    assert_equal "wrong argument type Lota::Graphics::SpriteBatch (expected Lota::Graphics::Texture)",
      batch_quad.message
    assert_raises(TypeError) { batch.add(nil, 5) }
    assert_raises(ArgumentError) { Lota::Graphics.draw(texture, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0) }
    assert_nil Lota::Graphics.draw(texture, nil)
  end

  # A texture's width and height, of its first mipmap or the one given,
  # counting from 1 (w__optMipmap, wrap_Texture.cpp:38-51).
  def test_a_texture_measures_a_mipmap_it_has
    assert_equal [8, 4], [texture.width, texture.height]
    assert_equal [8, 4], [texture.width(1), texture.height(1)]
    error = assert_raises(RuntimeError) { texture.width(2) }

    assert_equal "Invalid mipmap index: 2", error.message
  end

  # SpriteBatch:addLayer and setLayer (wrap_SpriteBatch.cpp:59-123) read
  # the layer, counting from 1, before the quad and placement add and set
  # read; only a batch of an array texture takes them, and only a layer it
  # has (SpriteBatch.cpp:135-174).
  def test_a_batch_of_an_array_texture_adds_and_sets_sprites_on_its_layers
    layers = Lota::Graphics::Canvas.new(2, 2, 2)
    layers.render_to(1) { Lota::Graphics.clear(0, 1, 0, 1) }
    layers.render_to(2) { Lota::Graphics.clear(1, 0, 0, 1) }
    batch = Lota::Graphics::SpriteBatch.new(layers)

    assert_equal [1, 2], [batch.add_layer(1), batch.add_layer(1, Lota::Graphics::Quad.new(0, 0, 1, 1, layers), 2, 0)]

    batch.layer = 1, 2
    canvas = Lota::Graphics::Canvas.new(4, 2)
    canvas.render_to do
      Lota::Graphics.clear(0, 0, 0, 1)
      Lota::Graphics.draw(batch)
    end
    pixels = Lota::Graphics.readback_texture(canvas)

    assert_equal [[1.0, 0.0, 0.0, 1.0], [0.0, 1.0, 0.0, 1.0], [0.0, 0.0, 0.0, 1.0]],
      [pixels.pixel(0, 0), pixels.pixel(2, 0), pixels.pixel(3, 0)]
  end

  def test_a_batch_raises_loves_errors_for_layers
    layers = Lota::Graphics::Canvas.new(2, 2, 2)
    batch = Lota::Graphics::SpriteBatch.new(layers, 1)
    flat = assert_raises(RuntimeError) { Lota::Graphics::SpriteBatch.new(texture).add_layer(1) }
    layer = assert_raises(RuntimeError) { batch.add_layer(3) }
    index = assert_raises(RuntimeError) { batch.layer = 5, 1 }

    assert_equal [
      "addLayer can only be called on a SpriteBatch that uses an Array Texture.",
      "Invalid layer: 3 (Texture has 2 layers)",
      "Invalid sprite index: 5",
    ], [flat.message, layer.message, index.message]
    assert_raises(TypeError) { batch.add_layer(1, nil, 5) }
    assert_raises(ArgumentError) { batch.layer = 1 }
  end

  # SPDX-SnippetBegin
  # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
  # SPDX-License-Identifier: Zlib

  # luax_checkstandardtransform (wrap_SpriteBatch.h:32-64) takes a
  # Transform in place of the numbers, after the quad when there is one,
  # in add, set, addLayer, and setLayer alike (wrap_SpriteBatch.cpp:36-83);
  # nil in place of the quad, with a Transform after it, is a missing quad.
  def test_a_transform_places_a_sprite_after_an_optional_quad
    green = Lota::Graphics::Canvas.new(1, 1, 2)
    green.render_to(1) { Lota::Graphics.clear(0, 1, 0, 1) }
    green.render_to(2) { Lota::Graphics.clear(0, 1, 0, 1) }
    quad = Lota::Graphics::Quad.new(0, 0, 1, 1, green)
    at = -> (x) { Lota::Math::Transform.new(x, 0) }
    batch = Lota::Graphics::SpriteBatch.new(green)
    batch.add_layer(1, at.(1))
    moved = batch.add_layer(2, quad, at.(7))
    batch.layer = moved, 2, quad, at.(3)
    moved = batch.add_layer(1, at.(7))
    batch.layer = moved, 1, at.(5)
    error = assert_raises(TypeError) { batch.add_layer(1, nil, at.(1)) }

    assert_equal "wrong argument type nil (expected Lota::Graphics::Quad)", error.message

    canvas = Lota::Graphics::Canvas.new(8, 1)
    canvas.render_to do
      Lota::Graphics.clear(0, 0, 0, 1)
      Lota::Graphics.draw(batch)
    end
    pixels = Lota::Graphics.readback_texture(canvas)

    assert_equal [0, 1, 0, 1, 0, 1, 0, 0], (0...8).map { |x| pixels.pixel(x, 0)[1].round }
  end

  # w_draw and w_drawLayer report nil in place of the quad as a missing
  # quad whatever follows it, a Transform too (wrap_Graphics.cpp:3278-3281
  # and 3294-3296).
  def test_draw_reports_nil_before_a_transform_as_a_missing_quad
    transform = Lota::Math::Transform.new
    layers = Lota::Graphics::Canvas.new(1, 1, 2)
    errors = [
      assert_raises(TypeError) { Lota::Graphics.draw(texture, nil, transform) },
      assert_raises(TypeError) { Lota::Graphics.draw_layer(layers, 1, nil, transform) },
    ]

    assert_equal ["wrong argument type nil (expected Lota::Graphics::Quad)"] * 2, errors.map(&:message)
  end

  def test_add_and_set_take_a_transform_as_draw_does
    green = Lota::Graphics::Canvas.new(1, 1)
    green.render_to { Lota::Graphics.clear(0, 1, 0, 1) }
    quad = Lota::Graphics::Quad.new(0, 0, 1, 1, green)
    at = -> (x) { Lota::Math::Transform.new(x, 0) }
    batch = Lota::Graphics::SpriteBatch.new(green)
    batch.add(at.(1))
    moved = batch.add(quad, at.(7))
    batch.set(moved, quad, at.(3))
    moved = batch.add(at.(7))
    batch.set(moved, at.(5))
    error = assert_raises(TypeError) { batch.add(nil, at.(1)) }

    assert_equal "wrong argument type nil (expected Lota::Graphics::Quad)", error.message

    canvas = Lota::Graphics::Canvas.new(8, 1)
    canvas.render_to do
      Lota::Graphics.clear(0, 0, 0, 1)
      Lota::Graphics.draw(batch)
    end
    pixels = Lota::Graphics.readback_texture(canvas)

    assert_equal [0, 1, 0, 1, 0, 1, 0, 0], (0...8).map { |x| pixels.pixel(x, 0)[1].round }
  end

  # SPDX-SnippetEnd
end
