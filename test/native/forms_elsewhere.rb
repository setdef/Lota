# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The forms LÖVE chooses outside its wrap files' C++, as
# test/native/forms.rb lists the others: in the functions love.physics's
# engine writes against the lua_State itself.
module Forms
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
  }.freeze
end
