# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# What a function does with an argument that the game leaves out, where
# LÖVE's wrapper has a default for it (vendor/love/src/modules).
class LeftOutArgumentsTest < Minitest::Test
  Graphics = Lota::Graphics

  def setup
    EngineHelper.open_window
    @seed = Lota::Math.random_state
    # Four pixels, each unlike the others, so a move, a turn, or a new size shows.
    pixels = Lota::Image::ImageData.new(2, 2)
    [[0, 0, 1, 0, 0], [1, 0, 0, 1, 0], [0, 1, 0, 0, 1], [1, 1, 1, 1, 1]].each { |x, y, *color| pixels.pixel = [x, y, *color, 1] }
    @image = Graphics::Image.new(pixels).tap { |image| image.filter = :nearest }
  end

  def teardown
    Lota::Math.random_state = @seed
  end

  # The pixels of what the block draws on black.
  def drawn(&draw)
    canvas = Graphics::Canvas.new(16, 16)
    Graphics.push(:all)
    Graphics.reset
    Graphics.set_canvas(canvas)
    Graphics.clear(0, 0, 0, 1)
    draw.call
    Graphics.set_canvas
    Graphics.readback_texture(canvas).string
  ensure
    Graphics.pop
  end

  def assert_draws_alike(one, other)
    picture = drawn(&one)

    assert picture.bytes.each_slice(4).any? { |red, green, blue, _| red + green + blue > 0 }, "nothing was drawn"
    assert_equal picture, drawn(&other)
  end

  # wrap_Graphics.cpp, w_scale: luaL_optnumber(L, 1, 1.0f), and the height
  # as the width.
  def test_a_scale_is_1_and_as_high_as_it_is_wide
    draw = -> { Graphics.draw(@image, 1, 1) }

    assert_draws_alike(-> { draw.call }, -> { Graphics.scale.then { draw.call } })
    assert_draws_alike(-> { Graphics.scale(3, 3).then { draw.call } }, -> { Graphics.scale(3).then { draw.call } })
  end

  # wrap_Graphics.cpp, w_print: luaL_optnumber(L, idx, 0.0).
  def test_text_in_a_font_given_starts_at_the_corner
    font = Graphics::Font.new(12)

    assert_draws_alike(-> { Graphics.print("Lo", font, 0, 0) }, -> { Graphics.print("Lo", font) })
    assert_draws_alike(-> { Graphics.print("Lo", font, 3, 0) }, -> { Graphics.print("Lo", font, 3) })
  end

  # wrap_SpriteBatch.cpp, w_SpriteBatch_add_or_set.
  def test_a_sprite_is_the_whole_texture_at_the_corner
    batch = -> (&fill) { Graphics::SpriteBatch.new(@image, 4).tap(&fill) }

    assert_draws_alike(-> { Graphics.draw(@image) }, -> { Graphics.draw(batch.call(&:add)) })
    assert_draws_alike(-> { Graphics.draw(@image) }, -> { Graphics.draw(batch.call { |sprites| sprites.add(9, 9).then { |index| sprites.set(index) } }) })
  end

  # wrap_RandomGenerator.cpp, w_RandomGenerator_randomNormal: 1 and 0.
  def test_a_normal_number_is_spread_by_1_around_0
    normal = -> (*arguments) { Lota::Math::RandomGenerator.new(7).then { Lota::Math.random_state = it.state }.then { Lota::Math.random_normal(*arguments) } }

    assert_equal normal.call(1, 0), normal.call
    assert_equal normal.call(3, 0), normal.call(3)
    refute_equal normal.call(3, 5), normal.call(3)
  end

  # wrap_Transform.cpp, w_Transform_setTransformation.
  def test_a_transformation_moves_turns_and_scales_nothing
    transform = Lota::Math::Transform.new(5, 6, 7, 8, 9)
    transform.transformation = [nil, nil]

    assert_equal Lota::Math::Transform.new.matrix, transform.matrix
  end

  # wrap_Sound.cpp, w_newSoundData: Decoder::DEFAULT_SAMPLE_RATE,
  # DEFAULT_BIT_DEPTH, and DEFAULT_CHANNELS.
  def test_silence_is_stereo_as_on_a_cd
    silence = Lota::Sound::SoundData.new(100)

    assert_equal [100, 44_100, 16, 2], [silence.sample_count, silence.sample_rate, silence.bit_depth, silence.channel_count]
  end

  # wrap_World.cpp and wrap_Physics.cpp, w_newBody: 0, 0, and static.
  def test_a_body_starts_static_at_the_origin
    body = Lota::Physics::Body.new(Lota::Physics::World.new)

    assert_equal [0.0, 0.0, :static], [body.x, body.y, body.get_type]
  end

  # A drawing placed by a Transform is drawn as with the same numbers.
  def test_a_sprite_batch_and_a_layers_quad_placed_by_a_transform
    placed = Lota::Math::Transform.new(3, 4, 0, 2)
    batch = Graphics::SpriteBatch.new(@image, 4).tap(&:add)
    layers = Graphics::ArrayImage.new([@image, @image].map { |image| Graphics.readback_texture(image) })
    quad = Graphics::Quad.new(1, 0, 1, 2, layers)

    assert_draws_alike(-> { Graphics.draw(batch, 3, 4, 0, 2) }, -> { Graphics.draw(batch, placed) })
    assert_draws_alike(-> { Graphics.draw_layer(layers, 2, quad, 3, 4, 0, 2) }, -> { Graphics.draw_layer(layers, 2, quad, placed) })
  end
end
