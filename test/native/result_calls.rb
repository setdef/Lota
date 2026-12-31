# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "forms"

# Calls of each public method that a game gives an argument or a block, and
# whose signature promises what comes back. take_result_calls.rb records what
# each returns and compares it with the signature.
#
# Where a method can return nil, fewer values, or another type, there is a call
# for each case a test can bring about, since a signature that leaves one out
# fails only when a call meets it. A method that no call here reaches fails the
# test.
module ResultCalls
  # The methods no call reaches, each with why.
  LEFT_OUT = {
    "Lota::Audio::RecordingDevice#start" => "needs a microphone",
    "Lota::Boot.new" => "Lota's own, which loads nothing of the engine's",
    "Lota::DefaultCallbacks#threaderror" => "always raises",
    "Lota::DefaultCallbacks#errorhandler" => "test/native/error_handler_test.rb calls its frame",
    "Lota::DefaultCallbacks#errhand" => "test/native/error_handler_test.rb calls its frame",
    "Lota::Joystick::Joystick#sensor_data" => "needs a gamepad with a sensor",
    "Lota::Sensor.data" => "needs a device with a sensor",
    "Lota::System.open_url" => "opens the computer's browser",
  }.freeze

  # What the calls are made on, beside what Forms::Things makes.
  class Things < Forms::Things
    thing(:data) { Lota::Data::ByteData.new(64) }
    thing(:anchor) { Lota::Physics::Body.new(world, 0, 0, :static) }

    # A Body of its own, since a gear takes the second Body of each joint.
    def fresh = Lota::Physics::Body.new(world, 0, 0, :dynamic)
  end

  # A call, or several, for each method.
  CALLS = [
    # The calls that write need a save folder.
    -> { Lota::Filesystem.identity = "lota-results" },
    -> { Lota::Audio.play(source) },
    -> { Lota::Audio.play([source, queueable]) },
    -> { Lota::Audio.pause },
    -> { Lota::Audio.pause(source) },
    lambda do
      Lota::Audio.set_effect("results", type: :reverb)
      Lota::Audio.effect("results")
      Lota::Audio.effect("no such effect")
      source.set_effect("results")
      source.effect("results")
      source.set_effect("results", type: :lowpass, highgain: 0.5)
      source.effect("results")
      source.effect("no such effect")
      source.set_effect("results", false)
      source.set_filter(type: :lowpass, volume: 0.5, highgain: 0.5)
      source.set_filter
    end,
    -> { Lota::Audio.set_mix_with_system(true) },
    -> { Lota::Audio.set_playback_device },
    -> { Lota::Audio.set_playback_device("no such device") },
    -> { Lota::Audio.set_output_spatialization(false) },
    -> { Lota::Audio::QueueableSource.new(44_100, 16, 1) },
    -> { Lota::Audio::Source.new(sound) },
    -> { source.tell(:samples) },
    -> { source.duration(:seconds) },
    -> { queueable.queue(sound) },

    -> { Lota.version_compatible?("12.0") },
    lambda do
      Lota::Event.push(:results)
      Lota::Event.poll { nil }
      Lota::Event.quit(1)
      Lota::Event.restart("again")
      Lota::Event.poll.to_a
    end,

    -> { Lota::Graphics.readback_texture(canvas) },
    -> { Lota::Graphics.readback_buffer(vertices) },
    -> { Lota::Graphics.readback_texture_async(canvas).wait },
    -> { Lota::Graphics.readback_buffer_async(vertices).wait },
    -> { Lota::Graphics.push { 1 } },
    -> { Lota::Graphics.push(:all) { nil } },
    -> { Lota::Graphics.texture_formats(canvas: true) },
    -> { Lota::Graphics.canvas_formats(false) },
    -> { Lota::Graphics.transform_point(1, 2) },
    -> { Lota::Graphics.inverse_transform_point(1, 2) },
    -> { Lota::Graphics.set_new_font(12) },
    -> { Lota::Graphics.validate_shader(false, Forms::COMPUTE) },
    -> { Lota::Graphics.validate_shader(false, "vec4 effect(") },
    -> { drawing_stencil { Lota::Graphics.stencil { 1 } } },

    -> { Lota::Window.desktop_dimensions(1) },
    -> { Lota::Window.display_name(1) },
    -> { Lota::Window.display_orientation(1) },
    -> { Lota::Window.fullscreen_modes(1) },
    -> { Lota::Window.to_pixels(1) },
    -> { Lota::Window.to_pixels(1, 2) },
    -> { Lota::Window.from_pixels(1) },
    -> { Lota::Window.from_pixels(1, 2) },
    -> { Lota::Window.set_fullscreen(false) },
    lambda do
      width, height, = Lota::Window.mode
      Lota::Window.set_mode(width, height)
      Lota::Window.update_mode(width, height)
    end,
    -> { Lota::Window.set_icon(image_data) },
    # The tests refuse every dialog (test/dialog_guard.rb).
    -> { refused_dialog { Lota::Window.show_message_box("Results", "of a message box") } },
    -> { refused_dialog { Lota::Window.show_message_box("Results", "of its buttons", %w[Yes No]) } },

    lambda do
      one, two = Array.new(2) { Lota::Physics::CircleShape.new(fresh, 1) }
      Lota::Physics.distance(one, two)
    end,
    -> { Lota::Physics.compute_linear_stiffness(1, 0.5, anchor, body) },
    -> { Lota::Physics.compute_linear_frequency(1, 1, anchor, body) },
    -> { Lota::Physics.compute_angular_stiffness(1, 0.5, anchor, body) },
    -> { Lota::Physics.compute_angular_frequency(1, 1, anchor, body) },
    -> { Lota::Physics.new_circle_body(world, :dynamic, 0, 0, 1) },
    -> { Lota::Physics.new_rectangle_body(world, :dynamic, 0, 0, 1, 1) },
    -> { Lota::Physics.new_polygon_body(world, :dynamic, [0, 0, 1, 0, 0, 1]) },
    -> { Lota::Physics.new_edge_body(world, :static, 0, 0, 1, 1) },
    -> { Lota::Physics.new_chain_body(world, :static, false, [0, 0, 1, 0]) },
    lambda do
      space = Lota::Physics::World.new(0, 0)
      Lota::Physics::CircleShape.new(Lota::Physics::Body.new(space, 10, 0, :static), 1)
      space.update(1 / 60.0)
      space.shapes_in_area(0, -5, 20, 5)
      space.ray_cast_any(0, 0, 20, 0)
      space.ray_cast_any(0, 5, 20, 5)
      space.ray_cast_closest(0, 0, 20, 0)
      space.ray_cast_closest(0, 5, 20, 5)
    end,

    -> { Lota::Data.hash(:string, :md5, "love") },
    -> { Lota::Data.hash(:data, :md5, "love") },
    lambda do
      %i[string data].each do |container|
        Lota::Data.compress(container, :zlib, "love")
        Lota::Data.decompress(container, compressed)
        Lota::Data.encode(container, :base64, "love")
        Lota::Data.decode(container, :base64, "bG92ZQ==")
        Lota::Data.pack(container, "I2", 1)
      end
    end,
    -> { Lota::Data.unpack("I2", "ab") },
    -> { Lota::Data.packed_size("I2") },
    -> { data.string(0, 4) },
    -> { data.perform_atomic { 1 } },
    -> { %i[float double int8 int16 int32 uint8 uint16 uint32].each { |type| data.public_send(type, 0, 2) } },
    -> { Lota::Data::DataView.new(data, 0, 8) },

    lambda do
      written { |to| to.write("1\n2\n") }
      Lota::Filesystem.write("results.rb", "1")
      Lota::Filesystem.load("results.rb")
      Lota::Filesystem.load("no such file")
      Lota::Filesystem.create_directory("results")
      Lota::Filesystem.write("results", "text")
      Lota::Filesystem.append("results", "text")
      Lota::Filesystem.append("results.rb", "")
      Lota::Filesystem.info("results.rb")
      Lota::Filesystem.info("no such file")
      Lota::Filesystem.exists("results.rb")
      Lota::Filesystem.read("results.rb")
      Lota::Filesystem.read(:data, "results.rb")
      Lota::Filesystem.read("no such file")
      Lota::Filesystem.lines("results.rb")
      Lota::Filesystem.lines("results.rb") { nil }
      Lota::Filesystem.directory_items("")
      Lota::Filesystem.real_directory("results.rb")
      Lota::Filesystem.real_directory("no such file")
      Lota::Filesystem.remove("results.rb")
      Lota::Filesystem.remove("no such file")
    end,
    lambda do
      %i[open_file open_native_file].each do |open|
        path = (open == :open_file) ? "conf.rb" : File.join(Lota::Filesystem.source, "conf.rb")
        Lota::Filesystem.public_send(open, path, :r).first&.close
        Lota::Filesystem.public_send(open, "#{path}/no such file", :r)
      end
      Lota::Filesystem.new_file("conf.rb")
    end,
    -> { Lota::Filesystem.new_file_data("love", "results.txt") },
    -> { Lota::Filesystem.new_file_data("resources/love.png") },
    -> { Lota::Filesystem.new_file_data("no such file") },
    lambda do
      reading = Lota::Filesystem.new_file("conf.rb").first
      reading.open(:r)
      reading.open(:r)
      reading.read(1)
      reading.read(:data, 1)
      reading.seek(0)
      reading.seek(1_000_000)
      reading.set_buffer(:full, 16)
      reading.set_buffer(:none, -1)
      reading.lines
      reading.write("x")
      reading.seek(0)
      reading.lines { nil }
      reading.close
      reading.read
      reading.write("x")
      reading.lines
      reading.open(:r) { 1 }
      missing = Lota::Filesystem.new_file("no such file").first
      missing.open(:r)
      missing.read
    end,
    lambda do
      to = Lota::Filesystem.new_file("results.txt").first
      to.open(:w)
      to.write("text")
      to.read(1)
      to.close
    end,
    lambda do
      Lota::Filesystem.mount("resources/test.zip", "results")
      Lota::Filesystem.unmount("resources/test.zip")
      Lota::Filesystem.mount("no such archive", "results")
      Lota::Filesystem.unmount("no such archive")
      resources = File.join(Lota::Filesystem.source, "resources")
      Lota::Filesystem.mount_full_path(resources, "results")
      Lota::Filesystem.unmount_full_path(resources)
      Lota::Filesystem.mount_common_path(:userappdata, "results")
      Lota::Filesystem.unmount_common_path(:userappdata)
    end,
    -> { Lota::Filesystem.full_common_path(:appsavedir) },
    -> { Lota::Filesystem.canonicalize_real_path("results") },

    -> { Lota::Font::BMFontRasterizer.new(bmfont, image_data) },
    -> { Lota::Font::GlyphData.new(rasterizer, "a") },
    -> { Lota::Font::ImageRasterizer.new("resources/font-letters-ab.png", "AB") },
    -> { Lota::Font::Rasterizer.new(12) },
    -> { rasterizer.glyph_data("a") },
    -> { rasterizer.glyphs?("a") },
    -> { Lota::Font::TrueTypeRasterizer.new(12) },

    -> { Lota::Graphics::ArrayImage.new([image_data]) },
    -> { Lota::Graphics::ArrayTexture.new([image_data]) },
    -> { Lota::Graphics::Canvas.new(4, 4) },
    -> { where_supported { Lota::Graphics::ComputeShader.new(Forms::COMPUTE) } },
    -> { Lota::Graphics::CubeImage.new("resources/cubemap.png") },
    -> { Lota::Graphics::CubeTexture.new(8, canvas: true) },
    -> { Lota::Graphics::Font.new(12) },
    -> { font.width("love") },
    -> { font.wrap("love and more love", 30) },
    -> { font.glyphs?("a") },
    -> { font.kerning("a", "v") },
    -> { Lota::Graphics::Buffer.new(:uint16, [1, 2, 3], index: true) },
    -> { Lota::Graphics::GraphicsBuffer.new(:uint16, [1, 2, 3], index: true) },
    -> { vertices.buffer_type?(:vertex) },
    -> { Lota::Graphics::Image.new(image_data) },
    -> { Lota::Graphics::ImageFont.new(pixel_font) },
    -> { Lota::Graphics::Mesh.new(3, :triangles) },
    lambda do
      mesh.vertex(1)
      mesh.vertex_attribute(1, 1)
      mesh.attribute_enabled?("VertexColor")
      custom.attach_attribute(Forms::TINT[:name], tints)
      custom.detach_attribute(Forms::TINT[:name])
      custom.detach_attribute(Forms::TINT[:name])
    end,
    -> { Lota::Graphics::ParticleSystem.new(image) },
    -> { Lota::Graphics::Quad.new(0, 0, 1, 1, 4, 4) },
    -> { Lota::Graphics::Shader.new(Forms::VERTICES) },
    lambda do
      uniforms.uniform?("tint")
      uniforms.stage?(:pixel)
      uniforms.send_color("tint", [1, 1, 1, 1])
    end,
    lambda do
      where_supported do
        compute = Lota::Graphics::ComputeShader.new(<<~GLSL)
          layout(std430) buffer Values { float values[]; };
          layout(local_size_x = 1) in;
          void computemain() { values[gl_GlobalInvocationID.x] = 1.0; }
        GLSL
        compute.buffer_format("Values")
      end
    end,
    -> { Lota::Graphics::SpriteBatch.new(image) },
    -> { batch.add(0, 0) },
    -> { layered.add_layer(1, 0, 0) },
    -> { Lota::Graphics::Text.new(font, "text") },
    -> { Lota::Graphics::TextBatch.new(font) },
    lambda do
      text.add("love")
      text.addf("love", 30, :left)
      text.width
      text.width(1)
      text.height(1)
      text.dimensions(1)
    end,
    -> { Lota::Graphics::Texture.new(4, 4) },
    lambda do
      %i[width height depth pixel_width pixel_height].each { |size| mipmapped.public_send(size, 1) }
      mipmapped.dimensions(1)
      mipmapped.pixel_dimensions(1)
      canvas.new_image_data
    end,
    -> { Lota::Graphics::TextureView.new(canvas) },
    -> { Lota::Graphics::Video.new("resources/sample.ogv") },
    -> { Lota::Graphics::VolumeImage.new([image_data]) },
    -> { Lota::Graphics::VolumeTexture.new([image_data]) },

    -> { Lota::Image.compressed?("resources/love.dxt1") },
    -> { Lota::Image.new_cube_faces(Lota::Image::ImageData.new("resources/cubemap.png")) },
    lambda do
      compressed_image = Lota::Image::CompressedData.new("resources/love.dxt1")
      compressed_image.width(1)
      compressed_image.height(1)
      compressed_image.dimensions(1)
    end,
    -> { Lota::Image::ImageData.new(4, 4) },
    -> { image_data.encode(:png) },
    lambda do
      %i[rgba8 r8 rg8 r16 rg16 rgba16 r16f rg16f rgba16f r32f rg32f rgba32f].each do |format|
        Lota::Image::ImageData.new(1, 1, format).pixel(0, 0)
      end
    end,

    lambda do
      guid = "0" * 32
      Lota::Joystick.gamepad_mapping_string(guid)
      Lota::Joystick.set_gamepad_mapping(guid, :a, :button, 1)
      Lota::Joystick.gamepad_mapping_string(guid)
      Lota::Joystick.save_gamepad_mappings("results.txt")
    end,
    lambda do
      with_joystick do |joystick|
        joystick.axis(1)
        joystick.axis(100)
        joystick.hat(1)
        joystick.hat(100)
        joystick.down?(1)
        joystick.gamepad_axis(:leftx)
        joystick.gamepad_down?(:a)
        joystick.gamepad_mapping(:a)
        joystick.gamepad_mapping(:dpup)
        joystick.gamepad_mapping(:leftx)
        joystick.gamepad_mapping(:misc1)
        joystick.set_vibration(1, 1)
        joystick.sensor?(:accelerometer)
        joystick.sensor_enabled?(:accelerometer)
      end
    end,

    -> { Lota::Keyboard.down?(:a) },
    -> { Lota::Keyboard.scancode_down?(:a) },
    -> { Lota::Keyboard.scancode_from_key(:a) },
    -> { Lota::Keyboard.key_from_scancode(:a) },
    -> { Lota::Keyboard.modifier_active?(:capslock) },

    -> { [Lota::Math.random, Lota::Math.random(2), Lota::Math.random(1, 2), Lota::Math.random(1.5, 2)] },
    -> { Lota::Math.random_normal(1, 0) },
    -> { Lota::Math.color_to_bytes(1, 1, 1) },
    -> { Lota::Math.color_to_bytes([1, 1, 1, 1]) },
    -> { Lota::Math.color_from_bytes(1, 1, 1) },
    -> { Lota::Math.color_from_bytes([1, 1, 1, 1]) },
    lambda do
      %i[gamma_to_linear linear_to_gamma].each do |convert|
        Lota::Math.public_send(convert, 0.5)
        Lota::Math.public_send(convert, 0.5, 0.5, 0.5, 0.5)
        Lota::Math.public_send(convert, [0.5, 0.5, 0.5])
      end
    end,
    -> { Lota::Math.convex?([0, 0, 1, 0, 0, 1]) },
    -> { Lota::Math.triangulate([0, 0, 1, 0, 0, 1]) },
    -> { [Lota::Math.perlin_noise(1), Lota::Math.simplex_noise(1, 2), Lota::Math.noise(1, 2, 3)] },
    lambda do
      made = Lota::Math::BezierCurve.new(0, 0, 1, 1, 2, 0)
      made.control_point(1)
      made.evaluate(0.5)
      made.segment(0, 0.5)
      made.render(1)
      made.render_segment(0, 0.5, 1)
    end,
    lambda do
      made = Lota::Math::RandomGenerator.new(1)
      made.random
      made.random(2)
      made.random(1.5, 2)
      made.random_normal(1)
    end,
    lambda do
      made = Lota::Math::Transform.new(1, 2)
      (made * made).transform_point(1, 2)
      made.inverse_transform_point(1, 2)
    end,

    -> { Lota::Mouse.system_cursor(:arrow) },
    -> { Lota::Mouse.down?(1) },
    -> { Lota::Mouse.set_relative_mode(false) },
    -> { Lota::Mouse::Cursor.new(image_data) },

    -> { body.type_of?("Object") },
    -> { Lota::Physics::World.new(0, 0) },
    lambda do
      made = fresh
      made.touching?(body)
      made.local_point(1, 2)
      made.world_point(1, 2)
      made.local_points(1, 2)
      made.world_points(1, 2)
      made.world_vector(1, 2)
      made.local_vector(1, 2)
      made.linear_velocity_from_world_point(1, 2)
      made.linear_velocity_from_local_point(1, 2)
    end,
    lambda do
      axis = Lota::Physics::RevoluteJoint.new(anchor, fresh, 0, 0)
      slide = Lota::Physics::PrismaticJoint.new(anchor, fresh, 0, 0, 1, 0)
      wheel = Lota::Physics::WheelJoint.new(fresh, fresh, 0, 0, 0, 1)
      Lota::Physics::GearJoint.new(axis, slide)
      world.update(1 / 60.0)
      axis.reaction_force(60)
      axis.reaction_torque(60)
      axis.motor_torque(60)
      slide.motor_force(60)
      wheel.motor_torque(60)
    end,
    -> { Lota::Physics::DistanceJoint.new(fresh, fresh, 0, 0, 1, 1) },
    -> { Lota::Physics::MouseJoint.new(fresh, 0, 0) },
    -> { Lota::Physics::FrictionJoint.new(fresh, fresh, 0, 0) },
    -> { Lota::Physics::WeldJoint.new(fresh, fresh, 0, 0) },
    -> { Lota::Physics::PulleyJoint.new(fresh, fresh, 0, -1, 1, -1, 0, 0, 1, 0) },
    -> { Lota::Physics::RopeJoint.new(fresh, fresh, 0, 0, 1, 1, 2) },
    -> { Lota::Physics::MotorJoint.new(fresh, fresh) },
    lambda do
      made = Lota::Physics::CircleShape.new(fresh, 1)
      made.test_point(0, 0)
      made.ray_cast(-5, 0, 5, 0, 1)
      made.ray_cast(-5, 5, 5, 5, 1)
      made.compute_aabb(0, 0, 0)
      made.bounding_box
      made.compute_mass(1)
    end,
    -> { Lota::Physics::PolygonShape.new(body, [0, 0, 1, 0, 0, 1]) },
    -> { Lota::Physics::EdgeShape.new(body, 0, 0, 1, 1) },
    lambda do
      made = Lota::Physics::ChainShape.new(body, false, 0, 0, 1, 1, 2, 0)
      made.point(1)
      made.child_edge(1)
    end,
    -> { Lota::Physics::RectangleShape.new(body, 1, 1) },
    -> { Lota::Physics::Fixture.new(body, Lota::Physics::CircleShape.new(1)) },

    lambda do
      mode = Lota::Window.mode.last
      mode.to_h.each_key { |name| mode[name] }
      mode[:no_such_field]
    end,
    -> { Lota::Sensor.name },
    -> { Lota::Sensor.sensor?(:accelerometer) },
    -> { Lota::Sensor.enabled?(:accelerometer) },

    -> { Lota::Sound::Decoder.new("resources/click.ogg") },
    -> { Lota::Sound::SoundData.new(64, 44_100, 16, 1) },
    -> { sound.sample(0) },
    -> { sound.slice(0, 2) },

    -> { Lota::Thread.channel("results") },
    lambda do
      channel.demand(0)
      sent = channel.push("love")
      channel.read?(sent)
      channel.demand(0)
      channel.supply("love", 0)
      channel.perform_atomic { 1 }
    end,
    lambda do
      thread = Lota::Thread::Thread.new("1 + 1\n")
      thread.start
      thread.wait
    end,

    lambda do
      Lota::Touch.touches
      with_finger do |finger|
        Lota::Touch.touches
        Lota::Touch.position(finger)
        Lota::Touch.pressure(finger)
        Lota::Touch.device_type(finger)
        Lota::Touch.mouse?(finger)
      end
    end,

    -> { Lota::Video::VideoStream.new("resources/sample.ogv") },
  ].freeze
end
