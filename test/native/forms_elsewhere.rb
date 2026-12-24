# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The forms LÖVE chooses outside its wrap files' C++, as
# test/native/forms.rb lists the others: in the functions love.physics's
# engine writes against the lua_State itself, and in the functions LÖVE
# writes in Lua, in its wrap_*.lua files.
module Forms
  # The functions that turn a color into bytes and back, by LÖVE's name.
  BYTES = { "colorToBytes" => :color_to_bytes, "colorFromBytes" => :color_from_bytes }.freeze

  # map_pixel with the rectangle it maps written as nils, and given.
  MAPPED = [
    -> { image_data.map_pixel(nil, nil, nil, nil) { |_x, _y, *color| color } },
    -> { image_data.map_pixel(0, 0, 2, 2) { |_x, _y, *color| color } },
  ].freeze

  # The forms of the function +name+ of BYTES.
  def self.bytes_forms(name)
    {
      "type r table" => [-> { Lota::Math.public_send(name, [1, 1, 1]) }, -> { Lota::Math.public_send(name, 1, 1, 1) }],
      "nil a" => [-> { Lota::Math.public_send(name, 1, 1, 1, nil) }, -> { Lota::Math.public_send(name, 1, 1, 1, 1) }],
    }
  end

  ELSEWHERE = {
    # love.physics's functions that the engine's own C++ reads.
    "Body:getWorldPoints" => { "lua_gettop" => [-> { body.world_points(0, 0) }, -> { body.world_points(0, 0, 1, 1) }] },
    "Body:getLocalPoints" => { "lua_gettop" => [-> { body.local_points(0, 0) }, -> { body.local_points(0, 0, 1, 1) }] },
    **{ "Shape:setCategory" => :category=, "Shape:setMask" => :mask= }.transform_values do |name|
      {
        "lua_istable 1" => -> { circle.public_send(name, [1, 2]) },
        "lua_gettop" => [-> { circle.public_send(name, []) }, -> { circle.public_send(name, 1) }, -> { circle.public_send(name, [1, 2]) }],
      }
    end,
    "Shape:rayCast" => {
      "lua_isnoneornil 7" => [-> { circle.ray_cast(0, 0, 9, 9, 1, 1, nil) }, -> { circle.ray_cast(0, 0, 9, 9, 1, 0, 0, 0) }],
    },
    "World:setCallbacks" => {
      "lua_gettop" => [
        -> { world.callbacks = [] },
        -> { world.callbacks = -> {} },
        -> { world.callbacks = -> {}, -> {}, -> {}, -> {} },
      ],
      "lua_isnoneornil i" => [-> { world.callbacks = nil, nil, -> {} }, -> { world.callbacks = -> {}, -> {} }],
    },
    "World:setContactFilter" => {
      "lua_isnoneornil 1" => [-> { world.contact_filter = nil }, -> { world.contact_filter = -> (_one, _other) { true } }],
    },
    # A query hands its block the arguments after its own.
    "World:queryShapesInArea" => {
      "lua_gettop" => [-> { world.query_shapes_in_area(0, 0, 9, 9) { true } }, -> { world.query_shapes_in_area(0, 0, 9, 9, :more) { true } }],
    },
    "World:queryBoundingBox" => {
      "lua_gettop" => [-> { world.query_bounding_box(0, 0, 9, 9) { true } }, -> { world.query_bounding_box(0, 0, 9, 9, :more) { true } }],
    },
    "World:rayCast" => { "lua_gettop" => [-> { world.ray_cast(0, 0, 9, 9) { 1 } }, -> { world.ray_cast(0, 0, 9, 9, :more) { 1 } }] },

    # LÖVE's Lua.
    "love.math.random" => {
      "nil l" => [-> { Lota::Math.random(nil) }, -> { Lota::Math.random(6) }],
      "nil u" => [-> { Lota::Math.random(6, nil) }, -> { Lota::Math.random(1, 6) }],
    },
    "RandomGenerator:random" => {
      "nil l" => [-> { generator.random(nil) }, -> { generator.random(6) }],
      "nil u" => [-> { generator.random(6, nil) }, -> { generator.random(1, 6) }],
    },
    "love.math.randomNormal" => {
      "nil stddev" => [-> { Lota::Math.random_normal(nil) }, -> { Lota::Math.random_normal(2) }],
      "nil mean" => [-> { Lota::Math.random_normal(2, nil) }, -> { Lota::Math.random_normal(2, 1) }],
    },
    "RandomGenerator:randomNormal" => {
      "nil stddev" => [-> { generator.random_normal(nil) }, -> { generator.random_normal(2) }],
      "nil mean" => [-> { generator.random_normal(2, nil) }, -> { generator.random_normal(2, 1) }],
    },
    **BYTES.to_h do |love, name|
      ["love.math.#{love}", bytes_forms(name)]
    end,
    **{ "love.math.gammaToLinear" => :gamma_to_linear, "love.math.linearToGamma" => :linear_to_gamma }.transform_values do |name|
      {
        "type r table" => [-> { Lota::Math.public_send(name, [1, 1, 1]) }, -> { Lota::Math.public_send(name, 1, 1, 1) }],
        "nil c" => [-> { Lota::Math.public_send(name, nil) }, -> { Lota::Math.public_send(name, 0.5) }],
      }
    end,
    **{ "love.math.noise" => :noise, "love.math.perlinNoise" => :perlin_noise, "love.math.simplexNoise" => :simplex_noise }
      .transform_values do |name|
        {
          "nil y" => [-> { Lota::Math.public_send(name, 1, nil) }, -> { Lota::Math.public_send(name, 1, 1) }],
          "nil z" => [-> { Lota::Math.public_send(name, 1, 1, nil) }, -> { Lota::Math.public_send(name, 1, 1, 1) }],
          "nil w" => [-> { Lota::Math.public_send(name, 1, 1, 1, nil) }, -> { Lota::Math.public_send(name, 1, 1, 1, 1) }],
        }
      end,
    "ImageData:setPixel" => {
      "type r table" => [-> { image_data.pixel = 0, 0, [1, 1, 1] }, -> { image_data.pixel = 0, 0, 1, 1, 1 }],
      "nil a" => [-> { image_data.pixel = 0, 0, 1, 1, 1, nil }, -> { image_data.pixel = 0, 0, 1, 1, 1, 1 }],
    },
    "ImageData:mapPixel" => %w[ix iy iw ih].to_h do |name|
      ["nil #{name}", MAPPED]
    end,
    "SoundData:getSample" => { "nil channel" => [-> { sound.sample(0, nil) }, -> { sound.sample(0, 1) }] },
    "SoundData:setSample" => {
      "nil channel" => [-> { sound.sample = 0, 0.5 }, -> { sound.sample = 0, 1, 0.5 }],
      "nil sample" => [-> { sound.sample = 0, 0.5, nil }, -> { sound.sample = 0, 1, 0.5 }],
    },
    "love.graphics.newVideo" => {
      "nil settings" => [-> { Graphics::Video.new("resources/sample.ogv", nil) }, -> { Graphics::Video.new("resources/sample.ogv", audio: false) }],
      "field audio" => -> { Graphics::Video.new("resources/sample.ogv", audio: false) },
      "field dpiscale" => -> { Graphics::Video.new("resources/sample.ogv", dpiscale: 2) },
    },
    "love.graphics.stencil" => {
      "nil action" => [-> { drawing_stencil { Graphics.stencil(nil) { nil } } }, -> { drawing_stencil { Graphics.stencil(:replace) { nil } } }],
      "nil value" => [-> { drawing_stencil { Graphics.stencil(:replace, nil) { nil } } }, -> { drawing_stencil { Graphics.stencil(:replace, 2) { nil } } }],
      "nil keepvalues" => [
        -> { drawing_stencil { Graphics.stencil(:replace, 1, nil) { nil } } },
        -> { drawing_stencil { Graphics.stencil(:replace, 1, true) { nil } } },
      ],
    },
    "love.graphics.setStencilTest" => {
      "nil mode" => [-> { drawing_stencil { Graphics.stencil_test = nil } }, -> { drawing_stencil { Graphics.stencil_test = :equal, 1 } }],
    },
  }.freeze
end
