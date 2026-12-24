# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The arguments LÖVE reads with a default, by luaL_optnumber and its like,
# which take a nil as left out. Each is under the read in LÖVE's code, as
# test/native/forms.rb lists the choices, with a call that writes a nil
# there. One call writes every nil its function takes at once. A String says
# why no nil reaches the read: LÖVE asks about the argument first, and reads it
# only where it has a value or is left out. A call shows that Lota takes the
# nil, not what it makes of it, which test/native/defaulted_nil_test.rb and
# the functions' own tests check.
module Forms
  # The readers of an argument with a default, by what they read.
  READERS = {
    number: "luaL_optnumber",
    integer: "luaL_optinteger",
    string: "luaL_optstring",
    boolean: "luax_optboolean",
    int: "luax_optint",
    clamped: "luax_optnumberclamped01",
  }.freeze

  # +calls+ under each read of +reads+, which gives the positions, as LÖVE's
  # code writes them, that each kind of reader reads.
  def self.defaulted(*calls, **reads)
    reads.flat_map { |kind, positions| Array(positions).map { |at| ["#{READERS.fetch(kind)} #{at}", calls] } }.to_h
  end

  # The nils of a whole placement: x, y, r, sx, sy, ox, oy, kx, and ky.
  UNPLACED = [nil] * 9

  # The forms of a function that places what it draws as
  # luax_checkstandardtransform reads (wrap_SpriteBatch.h), whose +call+
  # takes the placement: nine nils, the arguments its template tests a
  # Transform for and counts.
  def self.placed(&call)
    unplaced = -> { instance_exec(*UNPLACED, &call) }
    {
      **defaulted(unplaced, number: (0..8).map { |offset| "idx + #{offset}" }),
      "luax_istype idx Transform" => PLACED.call(call),
      "lua_gettop" => [unplaced, -> { instance_exec(1, 2, &call) }, -> { instance_exec(1, 2, 0, 1, 1, 0, 0, 0, 0, &call) }],
    }
  end

  # A reason: LÖVE reads the argument only where +given+.
  def self.only(given) = "LÖVE reads it only where #{given}"

  DEFAULTED = {
    "love.audio.newQueueableSource" => defaulted(-> { Lota::Audio::QueueableSource.new(44_100, 16, 1, nil) }, integer: 4),
    "love.audio.setPosition" => defaulted(-> { Lota::Audio.position = 1, 2, nil }, number: 3),
    "love.audio.setVelocity" => defaulted(-> { Lota::Audio.velocity = 1, 2, nil }, number: 3),
    "love.audio.setOutputSpatialization" => defaulted(-> { Lota::Audio.set_output_spatialization(false, nil) }, string: 2),
    "love.audio.setPlaybackDevice" => defaulted(-> { Lota::Audio.set_playback_device(nil) }, string: 1),
    "love.data.newDataView" => defaulted(-> { Lota::Data::DataView.new(bytes, 0, nil) }, integer: 3),
    "love.data.newByteData" => defaulted(-> { Lota::Data::ByteData.new(bytes, nil, nil) }, integer: [2, 3]),
    "love.data.compress" => defaulted(-> { Lota::Data.compress(:data, :zlib, "love", nil) }, integer: 4),
    "love.data.encode" => defaulted(-> { Lota::Data.encode(:string, :base64, "love", nil) }, integer: 4),
    "love.event.pump" => defaulted(-> { Lota::Event.pump(nil) }, number: 1),
    "love.filesystem.setIdentity" => defaulted(-> { Lota::Filesystem.identity = Lota::Filesystem.identity, nil }, boolean: 2),
    "love.filesystem.mount" => defaulted(
      -> { Lota::Filesystem.mount(archive, "at", nil) },
      -> { Lota::Filesystem.mount("missing.zip", "at", nil) },
      boolean: ["startidx + 1", 3],
    ),
    "love.filesystem.mountFullPath" => defaulted(
      -> { Lota::Filesystem.mount_full_path(Lota::Filesystem.save_directory, "forms-appended", nil, nil) },
      boolean: 4,
    ),
    "love.filesystem.mountCommonPath" => defaulted(
      -> { Lota::Filesystem.mount_common_path(:appsavedir, "forms-appended-common", nil, nil) },
      boolean: 4,
    ),
    "love.filesystem.read" => defaulted(
      -> { Lota::Filesystem.read("resources/test.txt", nil) },
      -> { Lota::Filesystem.read(:data, "resources/test.txt", nil) },
      integer: "startidx + 1",
    ),
    "love.filesystem.write" => defaulted(-> { Lota::Filesystem.write("forms.txt", "love", nil) }, integer: 3),
    "love.filesystem.append" => defaulted(-> { Lota::Filesystem.append("forms.txt", "love", nil) }, integer: 3),
    "love.font.newRasterizer" => {
      "luaL_optinteger 1" => only("argument 1 is a number or left out"),
      **defaulted(-> { Lota::Font::Rasterizer.new("resources/font.ttf", nil) }, integer: 2),
      **defaulted(-> { Lota::Font::Rasterizer.new(bmfont, image_data, nil) }, number: 3),
    },
    "love.font.newTrueTypeRasterizer" => {
      "luaL_optinteger 1" => only("argument 1 is a number or left out"),
      **defaulted(-> { Lota::Font::TrueTypeRasterizer.new("resources/font.ttf", nil) }, integer: 2),
    },
    "love.font.newBMFontRasterizer" => defaulted(-> { Lota::Font::BMFontRasterizer.new(bmfont, image_data, nil) }, number: 3),
    "love.font.newImageRasterizer" => defaulted(
      -> { Lota::Font::ImageRasterizer.new("resources/font-letters-ab.png", "AB", nil, nil) },
      integer: 3,
      number: 4,
    ),
    "love.graphics.clear" => defaulted(
      -> { Graphics.clear(0, 0, 0, nil) },
      -> { Graphics.clear([0, 0, 0, nil]) },
      number: ["element", 4],
    ),
    "love.graphics.discard" => defaulted(-> { Graphics.discard(nil, nil) }, -> { Graphics.discard([nil], nil) }, boolean: ["element", 1, 2]),
    "love.graphics.newCanvas" => defaulted(-> { Graphics::Canvas.new(nil, nil) }, integer: [1, 2]),
    "love.graphics.newSpriteBatch" => defaulted(-> { Graphics::SpriteBatch.new(image, nil) }, integer: 2),
    "love.graphics.newParticleSystem" => defaulted(-> { Graphics::ParticleSystem.new(image, nil) }, number: 2),
    "love.graphics.newMesh" => {
      **defaulted(-> { Graphics::Mesh.new([[0, 0, *[nil] * 6]] * 3, :triangles) }, number: "element", clamped: "element"),
      **defaulted(-> { Graphics::Mesh.new([{ buffer: named, location: 0, startindex: nil }], :triangles) }, integer: "startindex"),
    },
    "love.graphics.readbackBuffer" => defaulted(
      -> { Graphics.readback_buffer(numbers, nil, nil) },
      -> { Graphics.readback_buffer(numbers, 0, 16, floats(4), nil) },
      integer: [2, 3, 5],
    ),
    "love.graphics.readbackBufferAsync" => defaulted(
      -> { Graphics.readback_buffer_async(numbers, nil, nil) },
      -> { Graphics.readback_buffer_async(numbers, 0, 16, floats(4), nil) },
      integer: [2, 3, 5],
    ),
    **{ "love.graphics.readbackTexture" => :readback_texture, "love.graphics.readbackTextureAsync" => :readback_texture_async }
      .transform_values do |name|
        defaulted(
          -> { Graphics.public_send(name, canvas, nil, nil) },
          -> { Graphics.public_send(name, canvas, 1, 1, 0, 0, 4, 4, image_data, nil, nil) },
          integer: [3, 9, 10],
        )
      end,
    "love.graphics.setCanvas" => {
      **defaulted(-> { Graphics.set_canvas(cube, 1, nil) }, integer: "i + 2"),
      "luaL_optinteger i + 1" => only("argument i + 1 is a number"),
    },
    "love.graphics.setColor" => defaulted(-> { Graphics.color = 1, 1, 1, nil }, number: ["element", 4]),
    "love.graphics.setBackgroundColor" => defaulted(-> { Graphics.background_color = 0, 0, 0, nil }, number: ["element", 4]),
    "love.graphics.setDefaultFilter" => defaulted(-> { Graphics.default_filter = :linear, nil, nil }, string: 2, number: 3),
    "love.graphics.setDefaultMipmapFilter" => defaulted(-> { Graphics.default_mipmap_filter = :linear, nil }, number: 2),
    "love.graphics.draw" => {
      **placed { |*placement| Graphics.draw(image, *placement) },
      "luax_istype idx Transform" => [
        *PLACED.call(-> (*placement) { Graphics.draw(image, *placement) }),
        -> { Graphics.draw(image, quad, *UNPLACED) },
      ],
    },
    "love.graphics.drawLayer" => placed { |*placement| Graphics.draw_layer(layers, 1, *placement) },
    "love.graphics.drawInstanced" => placed { |*placement| Graphics.draw_instanced(mesh, 2, *placement) },
    "love.graphics.drawIndirect" => placed do |*placement|
      where_supported { Graphics.draw_indirect(mesh, four_arguments, 1, *placement) }
    end,
    "love.graphics.drawFromShader" => defaulted(
      -> { drawing { Graphics.draw_from_shader(:triangles, 3, nil) } },
      -> { drawing { Graphics.draw_from_shader(indices, 3, nil, nil) } },
      integer: [3, 4],
    ),
    "love.graphics.drawFromShaderIndirect" => defaulted(
      -> { drawing { where_supported { Graphics.draw_from_shader_indirect(:triangles, four_arguments, nil) } } },
      -> { drawing { where_supported { Graphics.draw_from_shader_indirect(indices, arguments, nil) } } },
      integer: 3,
    ),
    "love.graphics.print" => placed { |*placement| Graphics.print("a", *placement) }.merge(
      "luax_istype idx Transform" => [
        *PLACED.call(-> (*placement) { Graphics.print("a", *placement) }),
        -> { Graphics.print("a", font, *UNPLACED) },
      ],
    ),
    "love.graphics.printf" => defaulted(
      -> { Graphics.printf("a", 0, 0, 9, :left, *[nil] * 7) },
      -> { Graphics.printf("a", font, 0, 0, 9, :left, *[nil] * 7) },
      number: (4..10).map { |offset| "startidx + #{offset}" },
    ),
    "love.graphics.dispatchThreadgroups" => defaulted(
      -> { where_supported { Graphics.dispatch_threadgroups(Graphics::ComputeShader.new(COMPUTE), 1, nil, nil) } },
      integer: [3, 4],
    ),
    "love.graphics.dispatchIndirect" => defaulted(
      -> { where_supported { Graphics.dispatch_indirect(Graphics::ComputeShader.new(COMPUTE), threadgroups, nil) } },
      integer: 3,
    ),
    "love.graphics.copyBuffer" => defaulted(-> { Graphics.copy_buffer(numbers, more_numbers, nil, nil) }, integer: [3, 4]),
    "love.graphics.copyBufferToTexture" => defaulted(
      -> { Graphics.copy_buffer_to_texture(pixels, canvas, nil, nil, nil, nil) },
      integer: [3, 4, 6],
    ),
    "love.graphics.copyTextureToBuffer" => defaulted(
      -> { Graphics.copy_texture_to_buffer(canvas, pixels, nil, nil, nil, nil, nil, nil, nil, nil) },
      integer: [4, 9, 10],
    ),
    "love.graphics.setStencilMode" => defaulted(-> { Graphics.stencil_mode = :draw, nil }, integer: 2),
    "love.graphics.setStencilState" => defaulted(
      -> { Graphics.stencil_state = :keep, :always, nil, nil, nil },
      integer: 3,
      number: [4, 5],
    ),
    "love.graphics.points" => defaulted(-> { Graphics.points([[1, 2, nil, nil, nil, nil]]) }, clamped: "element"),
    "love.graphics.rectangle" => {
      **defaulted(-> { Graphics.rectangle(:fill, 0, 0, 4, 4, 1, nil) }, number: 7),
      "luaL_optnumber 6" => only("argument 6 has a value"),
    },
    "love.graphics.ellipse" => defaulted(-> { Graphics.ellipse(:fill, 0, 0, 4, nil) }, number: 5),
    "love.graphics.scale" => defaulted(-> { Graphics.scale(nil, nil) }, number: [1, 2]),
    "love.graphics.applyTransform" => placed { |*placement| Graphics.apply_transform(*placement) },
    "love.graphics.replaceTransform" => placed { |*placement| Graphics.replace_transform(*placement) },
    "love.math.newTransform" => defaulted(-> { Lota::Math::Transform.new(1, 2, *[nil] * 7) }, number: (3..9).to_a),
    "love.mouse.newCursor" => defaulted(-> { Lota::Mouse::Cursor.new(image_data, nil, nil) }, integer: [2, 3]),
    "love.physics.newWorld" => defaulted(-> { Physics::World.new(nil, nil, nil) }, number: [1, 2], boolean: 3),
    "love.physics.newBody" => defaulted(-> { Physics::Body.new(world, nil, nil) }, number: [2, 3]),
    "love.physics.newRectangleBody" => defaulted(-> { Physics.new_rectangle_body(world, :static, 0, 0, 1, 1, nil) }, number: 7),
    "love.physics.newRectangleShape" => defaulted(-> { Physics::RectangleShape.new(body, 0, 0, 1, 1, nil) }, number: "bodyidx + 5"),
    "love.physics.newDistanceJoint" => defaulted(-> { Physics::DistanceJoint.new(body, other, 0, 0, 1, 1, nil) }, boolean: 7),
    "love.physics.newRevoluteJoint" => defaulted(
      -> { Physics::RevoluteJoint.new(body, other, 0, 0, nil) },
      -> { Physics::RevoluteJoint.new(body, other, 0, 0, 1, 1, nil) },
      boolean: [5, 7],
    ),
    "love.physics.newPrismaticJoint" => defaulted(
      -> { Physics::PrismaticJoint.new(body, other, 0, 0, 1, 0, nil) },
      -> { Physics::PrismaticJoint.new(body, other, 0, 0, 1, 1, 1, 0, nil) },
      boolean: [7, 9],
    ),
    "love.physics.newPulleyJoint" => defaulted(
      -> { Physics::PulleyJoint.new(body, other, 0, 0, 5, 0, 0, 5, 5, 5, nil, nil) },
      number: 11,
      boolean: 12,
    ),
    "love.physics.newGearJoint" => defaulted(-> { Physics::GearJoint.new(revolute, Physics::RevoluteJoint.new(other, body, 0, 0), nil, nil) }, number: 3, boolean: 4),
    "love.physics.newFrictionJoint" => defaulted(
      -> { Physics::FrictionJoint.new(body, other, 0, 0, nil) },
      -> { Physics::FrictionJoint.new(body, other, 0, 0, 1, 1, nil) },
      boolean: [5, 7],
    ),
    "love.physics.newWeldJoint" => defaulted(
      -> { Physics::WeldJoint.new(body, other, 0, 0, nil) },
      -> { Physics::WeldJoint.new(body, other, 0, 0, 1, 1, nil) },
      boolean: [5, 7],
    ),
    "love.physics.newWheelJoint" => defaulted(
      -> { Physics::WheelJoint.new(body, other, 0, 0, 1, 0, nil) },
      -> { Physics::WheelJoint.new(body, other, 0, 0, 1, 1, 1, 0, nil) },
      boolean: [7, 9],
    ),
    "love.physics.newRopeJoint" => defaulted(-> { Physics::RopeJoint.new(body, other, 0, 0, 1, 1, 5, nil) }, boolean: 8),
    "love.physics.newMotorJoint" => defaulted(-> { Physics::MotorJoint.new(body, other, nil, nil) }, boolean: 4),
    "love.physics.newFixture" => defaulted(-> { Physics::Fixture.new(body, Physics::CircleShape.new(1), nil) }, number: 3),
    "love.sound.newDecoder" => defaulted(-> { Lota::Sound::Decoder.new("resources/click.ogg", nil) }, integer: 2),
    "love.sound.newSoundData" => defaulted(
      -> { Lota::Sound::SoundData.new(8, nil, nil, nil) },
      -> { Lota::Sound::SoundData.new("resources/click.ogg", nil) },
      integer: [2, 3, 4],
    ),
    "love.system.vibrate" => defaulted(-> { Lota::System.vibrate(nil) }, number: 1),
    "love.window.setMode" => defaulted(-> { Lota::Window.set_mode(800, 600, x: 1, y: nil) }, integer: ["x", "y"]),
    "love.window.updateMode" => defaulted(-> { Lota::Window.update_mode(x: nil, y: 1) }, integer: ["x", "y"]),
    "love.window.setPosition" => defaulted(-> { Lota::Window.position = 1, 1, 1, nil }, boolean: 4),
    "love.window.showMessageBox" => defaulted(
      -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", :info, nil) } },
      -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", ["OK"], nil, nil) } },
      boolean: [4, 5],
    ),
    "love.window.requestAttention" => defaulted(-> { Lota::Window.request_attention(nil) }, boolean: 1),
    "RecordingDevice:start" => {
      "luaL_optinteger 3" => "needs a microphone",
      "luaL_optinteger 4" => "needs a microphone",
      "luaL_optinteger 5" => "needs a microphone",
    },
    "Source:setPosition" => defaulted(-> { source.position = 1, 2, nil }, number: 4),
    "Source:setVelocity" => defaulted(-> { source.velocity = 1, 2, nil }, number: 4),
    "Source:setDirection" => defaulted(-> { source.direction = 1, 2, nil }, number: 4),
    "Source:setCone" => defaulted(-> { source.cone = 1, 2, nil, nil }, number: [4, 5]),
    "ByteData:setString" => defaulted(-> { bytes.string = "love", nil }, number: 3),
    "Data:getString" => defaulted(-> { bytes.string(nil) }, number: 2),
    "File:read" => defaulted(-> { file("test.txt").read(nil) }, -> { file("test.txt").read(:data, nil) }, number: "startidx"),
    "File:write" => defaulted(-> { written { |to| to.write("love", nil) } }, integer: 3),
    "File:setBuffer" => defaulted(-> { written { |to| to.set_buffer(:full, nil) } }, number: 3),
    "Buffer:setArrayData" => defaulted(-> { numbers.set_array_data(floats(4), nil, nil, nil) }, number: [3, 4]),
    "Font:getWrap" => defaulted(-> { font.wrap([[1, 1, 1, nil], "a b"], 9) }, number: "element"),
    "Font:setFilter" => defaulted(-> { font.filter = :linear, nil, nil }, string: 3, number: 4),
    "Mesh:setVertices" => defaulted(-> { custom.set_vertices(floats(6), nil) }, number: 3),
    "Mesh:attachAttribute" => defaulted(
      -> { mesh.attach_attribute("VertexPosition", custom, :pervertex, nil, nil) },
      -> { mesh.attach_attribute(0, custom, nil, nil, nil) },
      string: 5,
      int: 5,
      integer: 6,
    ),
    "Mesh:setVertexMap" => defaulted(
      -> { mesh.set_vertex_map(Lota::Data::ByteData.new("\0\0\1\0\2\0"), :uint16, nil) },
      integer: 4,
    ),
    **{
      "ParticleSystem:setParticleLifetime" => :particle_lifetime=,
      "ParticleSystem:setSpeed" => :speed=,
      "ParticleSystem:setRadialAcceleration" => :radial_acceleration=,
      "ParticleSystem:setTangentialAcceleration" => :tangential_acceleration=,
      "ParticleSystem:setLinearDamping" => :linear_damping=,
      "ParticleSystem:setRotation" => :rotation=,
      "ParticleSystem:setSpin" => :spin=,
    }.transform_values { |name| defaulted(-> { particles.public_send(name, [1, nil]) }, number: 3) },
    "ParticleSystem:setLinearAcceleration" => defaulted(-> { particles.linear_acceleration = 1, 1, nil, nil }, number: [4, 5]),
    "ParticleSystem:setEmissionArea" => defaulted(-> { particles.emission_area = :uniform, 1, 1, nil, nil }, number: 5, boolean: 6),
    "ParticleSystem:setColors" => defaulted(-> { particles.colors = [1, 1, 1, nil], [0, 0, 0, nil] }, number: "element"),
    "Shader:send" => defaulted(-> { uniforms.__send__(:send, "spots", floats(4), nil) }, integer: "startidx + 1"),
    "Shader:sendColor" => defaulted(-> { uniforms.send_color("tint", floats(4), nil) }, integer: "startidx + 1"),
    **{
      "SpriteBatch:add" => -> (*placement) { batch.add(*placement) },
      "SpriteBatch:set" => -> (*placement) { batch.set(1, *placement) },
      "SpriteBatch:addLayer" => -> (*placement) { layered.add_layer(1, *placement) },
      "SpriteBatch:setLayer" => -> (*placement) { layered.layer = [1, 1, *placement] },
    }.transform_values { |call| placed(&call) },
    "SpriteBatch:setColor" => defaulted(-> { batch.color = 1, 1, 1, nil }, number: ["element", 5]),
    "TextBatch:add" => defaulted(-> { text.add("a", *UNPLACED) }, number: (3..11).to_a),
    "TextBatch:addf" => defaulted(-> { text.addf("a", 9, :left, *UNPLACED) }, number: (5..13).to_a),
    **{ "TextBatch:getWidth" => :width, "TextBatch:getHeight" => :height, "TextBatch:getDimensions" => :dimensions }
      .transform_values { |name| defaulted(-> { text.public_send(name, nil) }, integer: 2) },
    "Texture:setFilter" => defaulted(-> { canvas.filter = :linear, nil, nil }, string: 3, number: 4),
    "Texture:setMipmapFilter" => defaulted(-> { mipmapped.mipmap_filter = :linear, nil }, number: 3),
    "Texture:setWrap" => defaulted(-> { canvas.wrap = :clamp, nil, nil }, string: [3, 4]),
    "Texture:replacePixels" => defaulted(-> { image.replace_pixels(image_data, nil, nil, nil, nil, nil) }, integer: 4, boolean: 7),
    "Texture:newImageData" => defaulted(-> { canvas.new_image_data(nil, nil) }, integer: 3),
    "Video:setFilter" => defaulted(-> { video.filter = :linear, nil, nil }, string: 3, number: 4),
    **{
      "CompressedImageData:getWidth" => :width,
      "CompressedImageData:getHeight" => :height,
      "CompressedImageData:getDimensions" => :dimensions,
    }.transform_values do |name|
      defaulted(-> { Lota::Image::CompressedData.new("resources/love.dxt1").public_send(name, nil) }, integer: 2)
    end,
    "ImageData:setPixel" => defaulted(
      -> { image_data.pixel = 0, 0, 1, 1, 1, nil },
      -> { image_data.pixel = 0, 0, [1, 1, 1, nil] },
      number: ["element", 7],
    ),
    "ImageData:paste" => defaulted(-> { image_data.paste(image_data, 0, 0, nil, nil, nil, nil) }, integer: [5, 6, 7, 8]),
    "ImageData:mapPixel" => defaulted(
      -> { image_data.map_pixel(nil, nil, nil, nil) { |_x, _y, *_color| [1, 1, 1, nil] } },
      int: [3, 4, 5, 6],
      number: "-1",
    ),
    "Joystick:setVibration" => defaulted(
      -> { with_joystick { |stick| stick.set_vibration(1, nil) } },
      -> { with_joystick { |stick| stick.set_vibration(1, 1, nil) } },
      number: [3, 4],
    ),
    "BezierCurve:insertControlPoint" => defaulted(-> { curve.insert_control_point(0, 0, nil) }, integer: 4),
    "BezierCurve:rotate" => defaulted(-> { curve.rotate(1, nil, nil) }, number: [3, 4]),
    "BezierCurve:scale" => defaulted(-> { curve.scale(2, nil, nil) }, number: [3, 4]),
    "BezierCurve:render" => defaulted(-> { curve.render(nil) }, integer: 2),
    "BezierCurve:renderSegment" => defaulted(-> { curve.render_segment(0, 1, nil) }, integer: 4),
    "RandomGenerator:randomNormal" => defaulted(-> { generator.random_normal(nil, nil) }, number: [2, 3]),
    "Transform:scale" => defaulted(-> { transform.scale(1, nil) }, number: 3),
    "Transform:setTransformation" => defaulted(-> { transform.transformation = UNPLACED }, number: (2..10).to_a),
    **{ "Body:applyForce" => :apply_force, "Body:applyLinearImpulse" => :apply_linear_impulse }.transform_values do |name|
      {
        "luax_optboolean 4" => only("argument 4 is true, false, or left out"),
        **defaulted(-> { body.public_send(name, 1, 1, 0, 0, nil) }, boolean: 6),
      }
    end,
    "Body:applyAngularImpulse" => defaulted(-> { body.apply_angular_impulse(1, nil) }, boolean: 3),
    "Body:applyTorque" => defaulted(-> { body.apply_torque(1, nil) }, boolean: 3),
    "Shape:rayCast" => defaulted(
      -> { circle.ray_cast(0, 0, 9, 9, 1, nil) },
      -> { circle.ray_cast(0, 0, 9, 9, 1, 0, 0, 0, nil) },
      integer: [6, 9],
    ),
    "Shape:computeAABB" => defaulted(-> { circle.compute_aabb(0, 0, 0, nil) }, integer: 4),
    "Shape:getBoundingBox" => defaulted(-> { circle.bounding_box(nil) }, integer: 1),
    "World:getShapesInArea" => defaulted(-> { world.shapes_in_area(0, 0, 9, 9, nil) }, integer: 5),
    "World:rayCastAny" => defaulted(-> { world.ray_cast_any(0, 0, 9, 9, nil) }, integer: 5),
    "World:rayCastClosest" => defaulted(-> { world.ray_cast_closest(0, 0, 9, 9, nil) }, integer: 5),
    "SoundData:copyFrom" => defaulted(-> { sound.copy_from(sound, 0, 1, nil) }, integer: 5),
    "SoundData:slice" => defaulted(-> { sound.slice(0, nil) }, integer: 3),
  }.freeze
end
