# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Calls with one argument more than each method reads, for the methods whose
# extra arguments Ruby can't refuse by itself: those that take any number of
# arguments, and the writers of several values
# (test/native/extra_arguments_test.rb). LÖVE ignores the argument.
module ExtraArguments
  # What the calls are made on, each made once, when a call first needs it.
  class Things
    def self.thing(name, &)
      define_method(name) { @things.fetch(name) { @things[name] = instance_exec(&) } }
    end

    def initialize
      @things = {}
    end

    thing(:sound) { Lota::Sound::SoundData.new(64, 44_100, 16, 1) }
    thing(:source) { Lota::Audio::Source.new(sound) }
    thing(:queueable) { Lota::Audio::QueueableSource.new(44_100, 16, 1) }
    thing(:bytes) { Lota::Data::ByteData.new(64) }
    thing(:archive) { Lota::Filesystem.new_file_data("not an archive", "a.zip").first }
    thing(:image_data) { Lota::Image::ImageData.new(4, 4) }
    thing(:image) { Lota::Graphics::Image.new(image_data) }
    thing(:mipmapped) { Lota::Graphics::Image.new(image_data, mipmaps: true) }
    thing(:canvas) { Lota::Graphics::Canvas.new(8, 8) }
    thing(:quad) { Lota::Graphics::Quad.new(0, 0, 1, 1, 4, 4) }
    thing(:font) { Lota::Graphics::Font.new(12) }
    thing(:rasterizer) { Lota::Font::Rasterizer.new(12) }
    thing(:text) { Lota::Graphics::TextBatch.new(font) }
    thing(:batch) { Lota::Graphics::SpriteBatch.new(image).tap { |batch| batch.add(0, 0) } }
    thing(:particles) { Lota::Graphics::ParticleSystem.new(image) }
    thing(:mesh) { Lota::Graphics::Mesh.new([[0, 0], [1, 0], [0, 1]], :triangles) }
    thing(:video) { Lota::Graphics::Video.new("resources/sample.ogv") }
    thing(:shader) do
      Lota::Graphics::Shader.new(<<~GLSL)
        uniform float strengths[2];
        uniform mat2 turn;
        uniform vec4 tint;
        vec4 effect(vec4 color, Image image, vec2 at, vec2 screen) {
          return color * strengths[0] * tint + vec4(turn[0], turn[1]);
        }
      GLSL
    end
    thing(:transform) { Lota::Math::Transform.new }
    thing(:curve) { Lota::Math::BezierCurve.new(0, 0, 1, 1) }
    thing(:generator) { Lota::Math::RandomGenerator.new }
    thing(:world) { Lota::Physics::World.new(0, 0) }
    thing(:body) { Lota::Physics::Body.new(world, 0, 0, :dynamic) }
    thing(:other) { Lota::Physics::Body.new(world, 5, 5, :dynamic) }
    thing(:circle) { Lota::Physics::CircleShape.new(body, 1) }
    thing(:edge) { Lota::Physics::EdgeShape.new(body, 0, 0, 1, 1) }
    thing(:chain) { Lota::Physics::ChainShape.new(body, false, 0, 0, 1, 1, 2, 0) }
    thing(:revolute) { Lota::Physics::RevoluteJoint.new(body, other, 0, 0) }
    thing(:prismatic) { Lota::Physics::PrismaticJoint.new(body, other, 0, 0, 1, 0) }
    thing(:motor) { Lota::Physics::MotorJoint.new(body, other) }
    thing(:mouse_joint) { Lota::Physics::MouseJoint.new(body, 0, 0) }
  end

  # Each method's name to a call of it with one argument too many.
  CALLS = {
    "Lota::Audio.play" => -> { Lota::Audio.play([source], source) },
    "Lota::Audio.stop" => -> { Lota::Audio.stop([source], source) },
    "Lota::Audio.pause" => -> { Lota::Audio.pause([source], source) },
    "Lota::Audio.position=" => -> { Lota::Audio.position = 1, 2, 3, 4 },
    "Lota::Audio.velocity=" => -> { Lota::Audio.velocity = 1, 2, 3, 4 },
    "Lota::Audio.orientation=" => -> { Lota::Audio.orientation = 0, 0, -1, 0, 1, 0, 7 },
    "Lota::Audio::Source#queue" => [
      -> { queueable.queue(sound, 0, 2, 3) },
      -> { queueable.queue(sound.ffi_pointer, 0, 2, 44_100, 16, 1, 7) },
    ],
    "Lota::Audio::Source#position=" => -> { source.position = 1, 2, 3, 4 },
    "Lota::Audio::Source#velocity=" => -> { source.velocity = 1, 2, 3, 4 },
    "Lota::Audio::Source#direction=" => -> { source.direction = 1, 2, 3, 4 },
    "Lota::Audio::Source#cone=" => -> { source.cone = 1, 2, 0, 1, 5 },
    "Lota::Audio::Source#volume_limits=" => -> { source.volume_limits = 0, 1, 2 },
    "Lota::Audio::Source#attenuation_distances=" => -> { source.attenuation_distances = 0, 1, 2 },
    "Lota::Data.hash" => -> { Lota::Data.hash(:string, :md5, "love", 4) },
    "Lota::Data::ByteData#string=" => -> { bytes.string = "love", 0, 2 },
    "Lota::Data::ByteData#float=" => -> { bytes.float = 0, [1, 2], 3 },
    "Lota::Data::ByteData#double=" => -> { bytes.double = 0, [1, 2], 3 },
    "Lota::Data::ByteData#int8=" => -> { bytes.int8 = 0, [1, 2], 3 },
    "Lota::Data::ByteData#uint8=" => -> { bytes.uint8 = 0, [1, 2], 3 },
    "Lota::Data::ByteData#int16=" => -> { bytes.int16 = 0, [1, 2], 3 },
    "Lota::Data::ByteData#uint16=" => -> { bytes.uint16 = 0, [1, 2], 3 },
    "Lota::Data::ByteData#int32=" => -> { bytes.int32 = 0, [1, 2], 3 },
    "Lota::Data::ByteData#uint32=" => -> { bytes.uint32 = 0, [1, 2], 3 },
    "Lota::Filesystem.identity=" => -> { Lota::Filesystem.identity = "lota-extra", false, 3 },
    "Lota::Filesystem.new_file_data" => -> { Lota::Filesystem.new_file_data("love", "a.txt", 3) },
    "Lota::Filesystem.mount" => [
      -> { Lota::Filesystem.mount("missing.zip", "at", false, 4) },
      -> { Lota::Filesystem.mount(archive, "at", false, 4) },
      -> { Lota::Filesystem.mount(archive, "a.zip", "at", false, 5) },
      -> { Lota::Filesystem.mount(bytes, "a.zip", "at", false, 5) },
    ],
    "Lota::Font::Rasterizer.new" => [
      -> { Lota::Font::Rasterizer.new(12, :normal, 1, 4) },
      -> { Lota::Font::Rasterizer.new("a.fnt", "a.png", 1, 4) },
    ],
    "Lota::Font::TrueTypeRasterizer.new" => -> { Lota::Font::TrueTypeRasterizer.new(12, :normal, 1, 4) },
    "Lota::Font::GlyphData.new" => -> { Lota::Font::GlyphData.new(rasterizer, "a", 3) },
    "Lota::Image::ImageData.new" => -> { Lota::Image::ImageData.new(1, 1, :rgba8, "love", 5) },
    "Lota::Image::ImageData#pixel=" => -> { image_data.pixel = 0, 0, 1, 1, 1, 1, 7 },
    "Lota::Graphics.apply_transform" => [
      -> { Lota::Graphics.apply_transform(transform, 1) },
      -> { Lota::Graphics.apply_transform(0, 0, 0, 1, 1, 0, 0, 0, 0, 10) },
    ],
    "Lota::Graphics.replace_transform" => [
      -> { Lota::Graphics.replace_transform(transform, 1) },
      -> { Lota::Graphics.replace_transform(0, 0, 0, 1, 1, 0, 0, 0, 0, 10) },
    ],
    "Lota::Graphics.projection=" => [
      -> { Lota::Graphics.projection = [*Array.new(16, 1.0), 17] },
      -> { Lota::Graphics.projection = transform, 2 },
    ],
    "Lota::Graphics.arc" => -> { Lota::Graphics.arc(:fill, :pie, 0, 0, 1, 0, 1, 8, 9) },
    "Lota::Graphics.clear" => [
      -> { Lota::Graphics.clear(0, 0, 0, 1, 0, 1, 7) },
      -> { Lota::Graphics.clear(true, 0, 1, 4) },
      -> { Lota::Graphics.clear([0, 0, 0], 0, 1, 4) },
    ],
    "Lota::Graphics.set_canvas" => -> { Lota::Graphics.set_canvas([canvas], canvas) },
    "Lota::Graphics.draw" => [
      -> { Lota::Graphics.draw(image, transform, 1) },
      -> { Lota::Graphics.draw(image, quad, transform, 1) },
    ],
    "Lota::Graphics.draw_layer" => [
      -> { Lota::Graphics.draw_layer(image, 1, transform, 1) },
      -> { Lota::Graphics.draw_layer(image, 1, quad, transform, 1) },
    ],
    "Lota::Graphics.draw_instanced" => -> { Lota::Graphics.draw_instanced(mesh, 1, transform, 1) },
    "Lota::Graphics.print" => [
      -> { Lota::Graphics.print("a", transform, 1) },
      -> { Lota::Graphics.print("a", font, transform, 1) },
    ],
    "Lota::Graphics.printf" => [
      -> { Lota::Graphics.printf("a", transform, 10, :left, 1) },
      -> { Lota::Graphics.printf("a", font, transform, 10, :left, 1) },
    ],
    "Lota::Graphics.draw_from_shader" => -> { Lota::Graphics.draw_from_shader(:triangles, 3, 1, image, 5) },
    "Lota::Graphics.set_new_font" => -> { Lota::Graphics.set_new_font(12, :normal, 1, 4) },
    "Lota::Graphics.color=" => -> { Lota::Graphics.color = 1, 1, 1, 1, 5 },
    "Lota::Graphics.background_color=" => -> { Lota::Graphics.background_color = 0, 0, 0, 1, 5 },
    "Lota::Graphics.default_filter=" => -> { Lota::Graphics.default_filter = :linear, :linear, 1, 4 },
    "Lota::Graphics.default_mipmap_filter=" => -> { Lota::Graphics.default_mipmap_filter = :linear, 0, 3 },
    "Lota::Graphics.blend_mode=" => -> { Lota::Graphics.blend_mode = :alpha, :alphamultiply, 3 },
    "Lota::Graphics.blend_state=" => -> { Lota::Graphics.blend_state = :add, :add, :one, :one, :zero, :zero, 7 },
    "Lota::Graphics.color_mask=" => -> { Lota::Graphics.color_mask = true, true, true, true, true },
    "Lota::Graphics.depth_mode=" => -> { Lota::Graphics.depth_mode = :always, false, 3 },
    "Lota::Graphics.scissor=" => -> { Lota::Graphics.scissor = 0, 0, 1, 1, 5 },
    "Lota::Graphics.stencil_state=" => -> { Lota::Graphics.stencil_state = :keep, :always, 0, 255, 255, 6 },
    "Lota::Graphics.stencil_mode=" => -> { Lota::Graphics.stencil_mode = :off, 1, 3 },
    "Lota::Graphics::Font.new" => [
      -> { Lota::Graphics::Font.new(12, :normal, 1, 4) },
      -> { Lota::Graphics::Font.new(rasterizer, 12) },
      -> { Lota::Graphics::Font.new("a.fnt", "a.png", 1, 4) },
    ],
    "Lota::Graphics::Font#filter=" => -> { font.filter = :linear, :linear, 1, 4 },
    "Lota::Graphics::Texture.new" => -> { Lota::Graphics::Texture.new(1, 1, 1, 4) },
    "Lota::Graphics::Image.new" => -> { Lota::Graphics::Image.new(image_data, 2) },
    "Lota::Graphics::ArrayTexture.new" => -> { Lota::Graphics::ArrayTexture.new([image_data], 2) },
    "Lota::Graphics::ArrayImage.new" => -> { Lota::Graphics::ArrayImage.new([image_data], 2) },
    "Lota::Graphics::CubeTexture.new" => -> { Lota::Graphics::CubeTexture.new(1, 2) },
    "Lota::Graphics::CubeImage.new" => -> { Lota::Graphics::CubeImage.new(1, 2) },
    "Lota::Graphics::VolumeTexture.new" => -> { Lota::Graphics::VolumeTexture.new([image_data], 2) },
    "Lota::Graphics::VolumeImage.new" => -> { Lota::Graphics::VolumeImage.new([image_data], 2) },
    "Lota::Graphics::Canvas.new" => -> { Lota::Graphics::Canvas.new(1, 1, 1, 4) },
    "Lota::Graphics::Texture#filter=" => -> { image.filter = :linear, :linear, 1, 4 },
    "Lota::Graphics::Texture#mipmap_filter=" => -> { mipmapped.mipmap_filter = :linear, 0, 3 },
    "Lota::Graphics::Texture#wrap=" => -> { image.wrap = :clamp, :clamp, :clamp, 4 },
    "Lota::Graphics::Quad#viewport=" => -> { quad.viewport = 0, 0, 1, 1, 4, 4, 7 },
    "Lota::Graphics::SpriteBatch.new" => -> { Lota::Graphics::SpriteBatch.new(image, 1, :dynamic, 4) },
    "Lota::Graphics::SpriteBatch#add" => [
      -> { batch.add(transform, 1) },
      -> { batch.add(quad, transform, 1) },
    ],
    "Lota::Graphics::SpriteBatch#set" => -> { batch.set(1, transform, 1) },
    "Lota::Graphics::SpriteBatch#add_layer" => -> { batch.add_layer(1, transform, 1) },
    "Lota::Graphics::SpriteBatch#layer=" => [
      -> { batch.layer = [1, 1, quad, *Array.new(10, 0)] },
      -> { batch.layer = 1, 1, transform, 4 },
    ],
    "Lota::Graphics::SpriteBatch#color=" => -> { batch.color = 1, 1, 1, 1, 5 },
    "Lota::Graphics::SpriteBatch#draw_range=" => -> { batch.draw_range = 1, 1, 3 },
    "Lota::Graphics::TextBatch#add" => [
      -> { text.add("a", transform, 1) },
      -> { text.add("a", 0, 0, 0, 1, 1, 0, 0, 0, 0, 10) },
    ],
    "Lota::Graphics::TextBatch#addf" => -> { text.addf("a", 10, :left, transform, 1) },
    "Lota::Graphics::Mesh#set_vertex_map" => [
      -> { mesh.set_vertex_map([1, 2, 3], 4) },
      -> { mesh.set_vertex_map(bytes, :uint16, 3, 4) },
    ],
    "Lota::Graphics::Mesh#vertex=" => [
      -> { mesh.vertex = 1, [0, 0], 3 },
      -> { mesh.vertex = [1, 0, 0, 0, 0, 1, 1, 1, 1, 10] },
    ],
    "Lota::Graphics::Mesh#vertex_attribute=" => -> { mesh.vertex_attribute = 1, 1, 0, 0, 5 },
    "Lota::Graphics::Mesh#attribute_enabled=" => -> { mesh.attribute_enabled = "VertexColor", true, 3 },
    "Lota::Graphics::Mesh#draw_range=" => -> { mesh.draw_range = 1, 3, 3 },
    "Lota::Graphics::ParticleSystem#particle_lifetime=" => -> { particles.particle_lifetime = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#position=" => -> { particles.position = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#emission_area=" => -> { particles.emission_area = :uniform, 1, 1, 0, false, 6 },
    "Lota::Graphics::ParticleSystem#speed=" => -> { particles.speed = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#linear_acceleration=" => -> { particles.linear_acceleration = 1, 2, 3, 4, 5 },
    "Lota::Graphics::ParticleSystem#radial_acceleration=" => -> { particles.radial_acceleration = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#tangential_acceleration=" => -> { particles.tangential_acceleration = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#linear_damping=" => -> { particles.linear_damping = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#rotation=" => -> { particles.rotation = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#spin=" => -> { particles.spin = 1, 2, 3 },
    "Lota::Graphics::ParticleSystem#offset=" => -> { particles.offset = 1, 2, 3 },
    "Lota::Graphics::Shader#send" => [
      -> { shader.__send__(:send, "strengths", 1, 2, 3) },
      -> { shader.__send__(:send, "strengths", bytes, 0, 8, 4) },
      -> { shader.__send__(:send, "turn", :column, [1, 0, 0, 1], [1, 0, 0, 1]) },
      -> { shader.__send__(:send, "turn", bytes, :column, 0, 16, 5) },
    ],
    "Lota::Graphics::Shader#send_color" => -> { shader.send_color("tint", [1, 1, 1, 1], [1, 1, 1, 1]) },
    "Lota::Graphics::Video#filter=" => -> { video.filter = :linear, :linear, 1, 4 },
    "Lota::Keyboard.down?" => -> { Lota::Keyboard.down?([:a], :b) },
    "Lota::Keyboard.scancode_down?" => -> { Lota::Keyboard.scancode_down?([:a], :b) },
    "Lota::Keyboard.text_input=" => -> { Lota::Keyboard.text_input = true, 0, 0, 1, 1, 6 },
    "Lota::Mouse.down?" => -> { Lota::Mouse.down?([1], 2) },
    "Lota::Mouse.position=" => -> { Lota::Mouse.position = 1, 2, 3 },
    "Lota::Math.triangulate" => -> { Lota::Math.triangulate([0, 0, 1, 0, 0, 1], 7) },
    "Lota::Math.convex?" => -> { Lota::Math.convex?([0, 0, 1, 0, 0, 1], 7) },
    "Lota::Math.random_seed=" => -> { Lota::Math.random_seed = 1, 2, 3 },
    "Lota::Math::BezierCurve.new" => -> { Lota::Math::BezierCurve.new([0, 0, 1, 1], 5) },
    "Lota::Math::BezierCurve#control_point=" => -> { curve.control_point = 1, 0, 0, 4 },
    "Lota::Math::RandomGenerator#seed=" => -> { generator.seed = 1, 2, 3 },
    "Lota::Math::Transform#transformation=" => -> { transform.transformation = 0, 0, 0, 1, 1, 0, 0, 0, 0, 10 },
    "Lota::Math::Transform#matrix=" => -> { transform.matrix = [:row, *Array.new(16, 1.0), 17] },
    "Lota::Physics.new_polygon_body" => -> { Lota::Physics.new_polygon_body(world, :static, [0, 0, 1, 0, 0, 1], 7, 8) },
    "Lota::Physics.new_chain_body" => -> { Lota::Physics.new_chain_body(world, :static, false, [0, 0, 1, 0], 5, 6) },
    "Lota::Physics::EdgeShape.new" => -> { Lota::Physics::EdgeShape.new(body, 0, 0, 1, 1, 2, 2, 3, 3, 9) },
    "Lota::Physics::PolygonShape.new" => -> { Lota::Physics::PolygonShape.new(body, [0, 0, 1, 0, 0, 1], 7, 8) },
    "Lota::Physics::ChainShape.new" => -> { Lota::Physics::ChainShape.new(body, false, [0, 0, 1, 0], 5, 6) },
    "Lota::Physics::FrictionJoint.new" => -> { Lota::Physics::FrictionJoint.new(body, other, 0, 0, 1, 1, false, 8) },
    "Lota::Physics::RevoluteJoint.new" => -> { Lota::Physics::RevoluteJoint.new(body, other, 0, 0, 1, 1, false, 0, 9) },
    "Lota::Physics::WeldJoint.new" => -> { Lota::Physics::WeldJoint.new(body, other, 0, 0, 1, 1, false, 0, 9) },
    "Lota::Physics::PrismaticJoint.new" => -> { Lota::Physics::PrismaticJoint.new(body, other, 0, 0, 1, 1, 1, 0, false, 0, 11) },
    "Lota::Physics::WheelJoint.new" => -> { Lota::Physics::WheelJoint.new(body, other, 0, 0, 1, 1, 1, 0, false, 10) },
    "Lota::Physics::Body#position=" => -> { body.position = 1, 2, 3 },
    "Lota::Physics::Body#transform=" => -> { body.transform = 1, 2, 3, 4 },
    "Lota::Physics::Body#kinematic_state=" => -> { body.kinematic_state = 1, 2, 3, 4, 5, 6, 7 },
    "Lota::Physics::Body#mass_data=" => -> { body.mass_data = 0, 0, 1, 1, 5 },
    "Lota::Physics::Body#linear_velocity=" => -> { body.linear_velocity = 1, 2, 3 },
    "Lota::Physics::Body#apply_force" => -> { body.apply_force(1, 1, 0, 0, true, 6) },
    "Lota::Physics::Body#apply_linear_impulse" => -> { body.apply_linear_impulse(1, 1, 0, 0, true, 6) },
    "Lota::Physics::Shape#filter_data=" => -> { circle.filter_data = 1, 1, 0, 4 },
    "Lota::Physics::Shape#ray_cast" => -> { circle.ray_cast(0, 0, 1, 1, 1, 0, 0, 0, 1, 10) },
    "Lota::Physics::CircleShape#point=" => -> { circle.point = 1, 2, 3 },
    "Lota::Physics::EdgeShape#next_vertex=" => -> { edge.next_vertex = 1, 2, 3 },
    "Lota::Physics::EdgeShape#previous_vertex=" => -> { edge.previous_vertex = 1, 2, 3 },
    "Lota::Physics::ChainShape#next_vertex=" => -> { chain.next_vertex = 1, 2, 3 },
    "Lota::Physics::ChainShape#previous_vertex=" => -> { chain.previous_vertex = 1, 2, 3 },
    "Lota::Physics::MouseJoint#target=" => -> { mouse_joint.target = 1, 2, 3 },
    "Lota::Physics::RevoluteJoint#limits=" => -> { revolute.limits = 0, 1, 2 },
    "Lota::Physics::PrismaticJoint#limits=" => -> { prismatic.limits = 0, 1, 2 },
    "Lota::Physics::MotorJoint#linear_offset=" => -> { motor.linear_offset = 0, 1, 2 },
    "Lota::Physics::World#gravity=" => -> { world.gravity = 0, 1, 2 },
    "Lota::Physics::World#callbacks=" => -> { world.callbacks = nil, nil, nil, nil, nil },
    "Lota::Sensor.name" => -> { Lota::Sensor.name(:accelerometer, 2) },
    "Lota::Sensor.enabled=" => -> { Lota::Sensor.enabled = :accelerometer, true, 3 },
    "Lota::Sound::SoundData#sample=" => -> { sound.sample = 0, 1, 0.5, 4 },
    "Lota::Window.position=" => -> { Lota::Window.position = 0, 0, 1, false, 5 },
    "Lota::Window.show_message_box" => -> { Lota::Window.show_message_box("a", "b", :info, true, 5) },
  }.transform_values { |calls| Array(calls) }.freeze

  # The methods that read every argument they're given, or hand it on.
  READS_EVERY_ARGUMENT = %w[
    Lota::Data#perform_atomic
    Lota::Data.pack
    Lota::Event.push
    Lota::Event.quit
    Lota::Event.restart
    Lota::Font::Rasterizer#glyphs?
    Lota::Graphics.line
    Lota::Graphics.points
    Lota::Graphics.polygon
    Lota::Graphics::Font#fallbacks=
    Lota::Graphics::Font#glyphs?
    Lota::Graphics::ParticleSystem#colors=
    Lota::Graphics::ParticleSystem#quads=
    Lota::Graphics::ParticleSystem#sizes=
    Lota::Physics::Body#local_points
    Lota::Physics::Body#world_points
    Lota::Physics::Shape#category=
    Lota::Physics::Shape#mask=
    Lota::Physics::World#query_bounding_box
    Lota::Physics::World#query_shapes_in_area
    Lota::Physics::World#ray_cast
    Lota::Thread::Channel#perform_atomic
    Lota::Thread::Thread#start
  ].freeze

  # The factories whose extra argument is LÖVE's own error, as they count
  # their arguments.
  LOVE_RAISES = {
    "Lota::Physics::CircleShape.new" => -> { Lota::Physics::CircleShape.new(body, 0, 0, 1, 4) },
    "Lota::Physics::RectangleShape.new" => -> { Lota::Physics::RectangleShape.new(body, 0, 0, 1, 1, 0, 6) },
  }.freeze

  # The methods of a joystick, to the test that plugs one in and calls each
  # with an extra argument.
  ELSEWHERE = {
    "Lota::Joystick::Joystick#down?" => "test/native/joystick_test.rb",
    "Lota::Joystick::Joystick#gamepad_down?" => "test/native/joystick_test.rb",
    "Lota::Joystick::Joystick#sensor_enabled=" => "test/native/joystick_test.rb",
  }.freeze

  # Every method listed here.
  def self.listed
    CALLS.keys + READS_EVERY_ARGUMENT + LOVE_RAISES.keys + ELSEWHERE.keys
  end
end
