# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The forms LÖVE's functions choose between by whether an argument is given,
# each under the test in LÖVE's code that asks, as test/native/forms.rb
# lists the others. Where LÖVE asks lua_isnoneornil or lua_isnil, a nil the
# caller writes is the same as leaving the argument out (translation.md, rule
# 46), so one call writes the nil and the other gives a value. Where it asks
# lua_isnone, one call leaves the argument out and the other gives it. LÖVE
# refuses a nil Body after asking, so a Shape's calls give none or one
# (test/native/written_nil_test.rb).
module Forms
  # A shader that makes its own vertices, which draw_from_shader needs.
  VERTICES = <<~GLSL
    #ifdef VERTEX
    vec4 position(mat4 transform_projection, vec4 vertex_position) {
      vec2 corners[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
      return vec4(corners[love_VertexID], 0.0, 1.0);
    }
    #endif

    #ifdef PIXEL
    vec4 effect(vec4 color, Image tex, vec2 texture_coords, vec2 screen_coords) {
      return color;
    }
    #endif
  GLSL

  # The functions that ask a joint's softness of one Body or two.
  SOFTNESS = %w[LinearStiffness LinearFrequency AngularStiffness AngularFrequency].to_h do |name|
    ["love.physics.compute#{name}", "compute_#{name.gsub(/(?<=[a-z])(?=[A-Z])/, '_').downcase}"]
  end.freeze

  # The functions that read of a display, which may be named.
  DISPLAYS = {
    "love.window.getDisplayOrientation" => :display_orientation,
    "love.window.getFullscreenModes" => :fullscreen_modes,
    "love.window.getDesktopDimensions" => :desktop_dimensions,
  }.freeze

  # A Texture's methods that take a mipmap, by LÖVE's name.
  MIPMAPPED = {
    "getWidth" => :width,
    "getHeight" => :height,
    "getDimensions" => :dimensions,
    "getDepth" => :depth,
    "getPixelWidth" => :pixel_width,
    "getPixelHeight" => :pixel_height,
    "getPixelDimensions" => :pixel_dimensions,
  }.freeze

  GIVEN = {
    "love.audio.newSource" => {
      "lua_isnone 3" => [-> { Lota::Audio::Source.new("resources/click.ogg", :stream) }, -> { Lota::Audio::Source.new("resources/click.ogg", :stream, :memory) }],
    },
    "love.audio.stop" => { "lua_isnone 1" => [-> { Lota::Audio.stop }, -> { Lota::Audio.stop(source) }] },
    "love.audio.pause" => { "lua_isnone 1" => [-> { Lota::Audio.pause }, -> { Lota::Audio.pause(source) }] },
    "love.audio.setEffect" => {
      "lua_isnoneornil 2" => [
        -> { Lota::Audio.set_effect("cave") },
        -> { Lota::Audio.set_effect("cave", nil) },
        -> { Lota::Audio.set_effect("cave", type: :reverb) },
      ],
    },
    "love.event.push" => { "lua_isnoneornil i" => [-> { Lota::Event.push(:test, 1, nil, 2) }, -> { Lota::Event.push(:test, 1, 2) }] },
    "love.event.setModalDrawCallback" => {
      "lua_isnoneornil 1" => [-> { Lota::Event.modal_draw_callback = -> {} }, -> { Lota::Event.modal_draw_callback = nil }],
    },
    "love.filesystem.mountFullPath" => {
      "lua_isnoneornil 3" => [
        -> { Lota::Filesystem.mount_full_path(Lota::Filesystem.save_directory, "forms-full", nil) },
        -> { Lota::Filesystem.mount_full_path(Lota::Filesystem.save_directory, "forms-read", :read) },
      ],
    },
    "love.filesystem.mountCommonPath" => {
      "lua_isnoneornil 3" => [
        -> { Lota::Filesystem.mount_common_path(:appsavedir, "forms-common", nil) },
        -> { Lota::Filesystem.mount_common_path(:appsavedir, "forms-common", :read) },
      ],
    },
    "love.filesystem.load" => {
      "lua_isnoneornil 2" => [-> { Lota::Filesystem.load(ruby_file, nil) }, -> { Lota::Filesystem.load(ruby_file, :bt) }],
    },
    "love.filesystem.newFile" => {
      "lua_isnoneornil 2" => [-> { Lota::Filesystem.new_file("resources/test.txt", nil) }, -> { Lota::Filesystem.new_file("resources/test.txt", :r).first.close }],
    },
    "love.font.newRasterizer" => {
      "lua_isnone 1" => [-> { Lota::Font::Rasterizer.new }, -> { Lota::Font::Rasterizer.new(12) }],
      "lua_isnoneornil 2" => [-> { Lota::Font::Rasterizer.new(12, nil) }, -> { Lota::Font::Rasterizer.new(12, :mono) }],
      "lua_isnoneornil 3" => [-> { Lota::Font::Rasterizer.new("resources/font.ttf", 12, nil) }, -> { Lota::Font::Rasterizer.new("resources/font.ttf", 12, :mono) }],
      "lua_isnoneornil startidx" => [-> { Lota::Font::Rasterizer.new(12, nil) }, -> { Lota::Font::Rasterizer.new(12, :mono) }],
      "lua_isnoneornil startidx + 1" => [-> { Lota::Font::Rasterizer.new(12, :mono, nil) }, -> { Lota::Font::Rasterizer.new(12, :mono, 2) }],
    },
    "love.font.newTrueTypeRasterizer" => {
      "lua_isnone 1" => [-> { Lota::Font::TrueTypeRasterizer.new }, -> { Lota::Font::TrueTypeRasterizer.new(12) }],
      "lua_isnoneornil 2" => [-> { Lota::Font::TrueTypeRasterizer.new(12, nil) }, -> { Lota::Font::TrueTypeRasterizer.new(12, :mono) }],
      "lua_isnoneornil 3" => [
        -> { Lota::Font::TrueTypeRasterizer.new("resources/font.ttf", 12, nil) },
        -> { Lota::Font::TrueTypeRasterizer.new("resources/font.ttf", 12, :mono) },
      ],
      "lua_isnoneornil startidx" => [-> { Lota::Font::TrueTypeRasterizer.new(12, nil) }, -> { Lota::Font::TrueTypeRasterizer.new(12, :mono) }],
      "lua_isnoneornil startidx + 1" => [-> { Lota::Font::TrueTypeRasterizer.new(12, :mono, nil) }, -> { Lota::Font::TrueTypeRasterizer.new(12, :mono, 2) }],
    },
    "love.font.newBMFontRasterizer" => {
      "lua_isnoneornil 2" => [-> { Lota::Font::BMFontRasterizer.new(paged, nil) }, -> { Lota::Font::BMFontRasterizer.new(paged, image_data) }],
    },
    "love.graphics.newCanvas" => {
      "lua_isnoneornil idx" => [-> { Graphics::Canvas.new(4, 4, nil) }, -> { Graphics::Canvas.new(4, 4, msaa: 0) }],
    },
    "love.graphics.newTexture" => {
      "lua_isnoneornil idx" => [
        -> { Graphics::Texture.new(image_data, nil) },
        -> { Graphics::Texture.new(4, 4, nil, nil) },
        -> { Graphics::Texture.new(image_data, mipmaps: true) },
      ],
    },
    "love.graphics.newImage" => {
      "lua_isnoneornil idx" => [-> { Graphics::Image.new(image_data, nil) }, -> { Graphics::Image.new(image_data, mipmaps: true) }],
    },
    "love.graphics.newCubeTexture" => {
      "lua_isnoneornil idx" => [-> { Graphics::CubeTexture.new(4, nil) }, -> { Graphics::CubeTexture.new(4, linear: true) }],
    },
    "love.graphics.newCubeImage" => {
      "lua_isnoneornil idx" => [-> { Graphics::CubeImage.new(4, nil) }, -> { Graphics::CubeImage.new(4, linear: true) }],
    },
    "love.graphics.newArrayTexture" => {
      "lua_isnoneornil idx" => [-> { Graphics::ArrayTexture.new(4, 4, 2, nil) }, -> { Graphics::ArrayTexture.new(4, 4, 2, linear: true) }],
    },
    "love.graphics.newArrayImage" => {
      "lua_isnoneornil idx" => [-> { Graphics::ArrayImage.new(4, 4, 2, nil) }, -> { Graphics::ArrayImage.new(4, 4, 2, linear: true) }],
    },
    "love.graphics.newVolumeTexture" => {
      "lua_isnoneornil idx" => [-> { Graphics::VolumeTexture.new(4, 4, 2, nil) }, -> { Graphics::VolumeTexture.new(4, 4, 2, linear: true) }],
    },
    "love.graphics.newVolumeImage" => {
      "lua_isnoneornil idx" => [-> { Graphics::VolumeImage.new(4, 4, 2, nil) }, -> { Graphics::VolumeImage.new(4, 4, 2, linear: true) }],
    },
    "love.graphics.newQuad" => {
      "lua_isnoneornil 7" => [-> { Graphics::Quad.new(0, 0, 1, 1, 4, 4, nil) }, -> { Graphics::Quad.new(0, 0, 1, 1, 2, 4, 4) }],
    },
    "love.graphics.newShader" => {
      "lua_isnoneornil optionsidx" => [-> { Graphics::Shader.new(SHADER, nil) }, -> { Graphics::Shader.new(SHADER, debugname: "forms") }],
    },
    "love.graphics.newComputeShader" => {
      "lua_isnoneornil optionsidx" => [
        -> { where_supported { Graphics::ComputeShader.new(COMPUTE, nil) } },
        -> { where_supported { Graphics::ComputeShader.new(COMPUTE, debugname: "forms") } },
      ],
    },
    "love.graphics.validateShader" => {
      "lua_isnoneornil optionsidx" => [-> { Graphics.validate_shader(false, SHADER, nil) }, -> { Graphics.validate_shader(false, SHADER, debugname: "forms") }],
    },
    # LÖVE checks that its settings are a table before it asks, so no call
    # gives it none.
    "love.graphics.newBuffer" => { "lua_isnoneornil idx" => -> { Graphics::Buffer.new(FLOAT, 4, vertex: true) } },
    "love.graphics.newMesh" => {
      "lua_isnoneornil idx" => [-> { Graphics::Mesh.new(3, :fan, nil) }, -> { Graphics::Mesh.new(3, :fan, :static) }],
    },
    "love.graphics.newTextBatch" => {
      "lua_isnoneornil 2" => [-> { Graphics::TextBatch.new(font, nil) }, -> { Graphics::TextBatch.new(font, "a") }],
    },
    "love.graphics.newText" => { "lua_isnoneornil 2" => [-> { Graphics::Text.new(font, nil) }, -> { Graphics::Text.new(font, "a") }] },
    "love.graphics.readbackBuffer" => {
      "lua_isnoneornil 4" => [-> { Graphics.readback_buffer(numbers, 0, 16, nil) }, -> { Graphics.readback_buffer(numbers, 0, 16, floats(4)) }],
    },
    "love.graphics.readbackBufferAsync" => {
      "lua_isnoneornil 4" => [-> { Graphics.readback_buffer_async(numbers, 0, 16, nil) }, -> { Graphics.readback_buffer_async(numbers, 0, 16, floats(4)) }],
    },
    **{ "love.graphics.readbackTexture" => :readback_texture, "love.graphics.readbackTextureAsync" => :readback_texture_async }.transform_values do |name|
      {
        "lua_isnoneornil 2" => [-> { Graphics.public_send(name, canvas, nil) }, -> { Graphics.public_send(name, canvas, 1, 1) }],
        "lua_isnoneornil 4" => [-> { Graphics.public_send(name, canvas, 1, 1, nil) }, -> { Graphics.public_send(name, canvas, 1, 1, 0, 0, 4, 4) }],
        "lua_isnoneornil 8" => [
          -> { Graphics.public_send(name, canvas, 1, 1, 0, 0, 4, 4, nil) },
          -> { Graphics.public_send(name, canvas, 1, 1, 0, 0, 4, 4, image_data, 0, 0) },
        ],
      }
    end,
    "love.graphics.setCanvas" => {
      "lua_isnoneornil 1" => [-> { Graphics.set_canvas(nil) }, -> { Graphics.canvas = nil }, -> { Graphics.canvas = canvas }],
    },
    "love.graphics.setColorMask" => { "lua_isnoneornil 1" => [-> { Graphics.color_mask = nil }, -> { Graphics.color_mask = true }] },
    "love.graphics.setBlendMode" => {
      "lua_isnoneornil 2" => [-> { Graphics.blend_mode = :alpha, nil }, -> { Graphics.blend_mode = :alpha, :premultiplied }],
    },
    "love.graphics.setBlendState" => {
      "lua_isnoneornil 1" => [-> { Graphics.blend_state = nil }, -> { Graphics.blend_state = :add, :one, :zero }],
    },
    "love.graphics.setDefaultMipmapFilter" => {
      "lua_isnoneornil 1" => [-> { Graphics.default_mipmap_filter = nil }, -> { Graphics.default_mipmap_filter = :linear }],
    },
    "love.graphics.setDepthMode" => {
      "lua_isnoneornil 1" => [-> { Graphics.depth_mode = nil }, -> { Graphics.depth_mode = :always, false }],
      "lua_isnoneornil 2" => [-> { Graphics.depth_mode = nil, nil }, -> { Graphics.depth_mode = :always, false }],
    },
    "love.graphics.setShader" => { "lua_isnoneornil 1" => [-> { Graphics.shader = nil }, -> { Graphics.shader = shader }] },
    "love.graphics.draw" => {
      "lua_isnil 2" => [-> { Graphics.draw(image, nil) }, -> { Graphics.draw(image, quad) }],
      "lua_isnoneornil 3" => [-> { Graphics.draw(image, nil, nil) }, -> { Graphics.draw(image, quad, 1, 2) }],
    },
    "love.graphics.drawLayer" => {
      "lua_isnil startidx" => [-> { Graphics.draw_layer(layers, 1, nil) }, -> { Graphics.draw_layer(layers, 1, quad) }],
      "lua_isnoneornil startidx + 1" => [-> { Graphics.draw_layer(layers, 1, nil, nil) }, -> { Graphics.draw_layer(layers, 1, quad, 1, 2) }],
    },
    "love.graphics.drawFromShader" => {
      "lua_isnoneornil 4" => [
        -> { drawing { Graphics.draw_from_shader(:triangles, 3, 1, nil) } },
        -> { drawing { Graphics.draw_from_shader(:triangles, 3, 1, image) } },
      ],
      "lua_isnoneornil 5" => [
        -> { drawing { Graphics.draw_from_shader(indices, 3, 1, 1, nil) } },
        -> { drawing { Graphics.draw_from_shader(indices, 3, 1, 1, image) } },
      ],
    },
    "love.graphics.drawFromShaderIndirect" => {
      "lua_isnoneornil 4" => [
        -> { drawing { where_supported { Graphics.draw_from_shader_indirect(:triangles, four_arguments, 1, nil) } } },
        -> { drawing { where_supported { Graphics.draw_from_shader_indirect(:triangles, four_arguments, 1, image) } } },
      ],
    },
    "love.graphics.printf" => {
      "lua_isnoneornil formatidx + 1" => [-> { Graphics.printf("a", 0, 0, 9, nil) }, -> { Graphics.printf("a", 0, 0, 9, :center) }],
    },
    "love.graphics.copyBuffer" => {
      "lua_isnoneornil 5" => [-> { Graphics.copy_buffer(numbers, more_numbers, 0, 0, nil) }, -> { Graphics.copy_buffer(numbers, more_numbers, 0, 0, 16) }],
    },
    "love.graphics.copyBufferToTexture" => {
      "lua_isnoneornil 7" => [
        -> { Graphics.copy_buffer_to_texture(pixels, canvas, 0, 0, 1, 1, nil) },
        -> { Graphics.copy_buffer_to_texture(pixels, canvas, 0, 0, 1, 1, 0, 0, 2, 2) },
      ],
    },
    "love.graphics.copyTextureToBuffer" => {
      "lua_isnoneornil 5" => [
        -> { Graphics.copy_texture_to_buffer(canvas, pixels, 1, 1, nil) },
        -> { Graphics.copy_texture_to_buffer(canvas, pixels, 1, 1, 0, 0, 2, 2) },
      ],
    },
    "love.graphics.setScissor" => (1..4).to_h do |index|
      ["lua_isnil #{index}", [-> { Graphics.scissor = nil, nil, nil, nil }, -> { Graphics.scissor = 0, 0, 4, 4 }]]
    end,
    "love.graphics.setStencilMode" => {
      "lua_isnoneornil 1" => [-> { Graphics.stencil_mode = nil }, -> { Graphics.stencil_mode = :draw, 1 }],
    },
    "love.graphics.setStencilState" => {
      "lua_isnoneornil 1" => [-> { Graphics.stencil_state = nil }, -> { Graphics.stencil_state = :keep, :equal, 1 }],
    },
    "love.graphics.rectangle" => {
      "lua_isnoneornil 6" => [-> { Graphics.rectangle(:fill, 0, 0, 1, 1, nil) }, -> { Graphics.rectangle(:fill, 0, 0, 1, 1, 1) }],
      "lua_isnoneornil 8" => [-> { Graphics.rectangle(:fill, 0, 0, 1, 1, 1, 1, nil) }, -> { Graphics.rectangle(:fill, 0, 0, 1, 1, 1, 1, 8) }],
    },
    "love.graphics.circle" => {
      "lua_isnoneornil 5" => [-> { Graphics.circle(:fill, 0, 0, 1, nil) }, -> { Graphics.circle(:fill, 0, 0, 1, 8) }],
    },
    "love.graphics.ellipse" => {
      "lua_isnoneornil 6" => [-> { Graphics.ellipse(:fill, 0, 0, 2, 1, nil) }, -> { Graphics.ellipse(:fill, 0, 0, 2, 1, 8) }],
    },
    "love.graphics.arc" => {
      "lua_isnoneornil startidx + 5" => [-> { Graphics.arc(:fill, :pie, 0, 0, 1, 0, 1, nil) }, -> { Graphics.arc(:fill, 0, 0, 1, 0, 1, 8) }],
    },
    "love.graphics.push" => { "lua_isnoneornil 1" => [-> { Graphics.push(nil) { nil } }, -> { Graphics.push(:all) { nil } }] },
    "love.image.newImageData" => {
      "lua_isnoneornil 3" => [-> { Lota::Image::ImageData.new(1, 1, nil) }, -> { Lota::Image::ImageData.new(1, 1, :rgba8) }],
      "lua_isnoneornil 4" => [-> { Lota::Image::ImageData.new(1, 1, :rgba8, nil) }, -> { Lota::Image::ImageData.new(1, 1, :rgba8, "love") }],
    },
    "love.joystick.saveGamepadMappings" => {
      "lua_isnoneornil 1" => [-> { Lota::Joystick.save_gamepad_mappings(nil) }, -> { Lota::Joystick.save_gamepad_mappings("forms-mappings.txt") }],
    },
    "love.math.newTransform" => {
      "lua_isnoneornil 1" => [-> { Lota::Math::Transform.new(nil) }, -> { Lota::Math::Transform.new(1, 2) }],
    },
    "love.mouse.setCursor" => {
      "lua_isnoneornil 1" => [-> { Lota::Mouse.cursor = nil }, -> { Lota::Mouse.cursor = Lota::Mouse::Cursor.new(image_data) }],
    },
    "love.physics.newBody" => {
      "lua_isnoneornil 4" => [-> { Physics::Body.new(world, 0, 0, nil) }, -> { Physics::Body.new(world, 0, 0, :dynamic) }],
    },
    "love.physics.newEdgeBody" => {
      "lua_isnoneornil 7" => [
        -> { Physics.new_edge_body(world, :static, 0, 0, 1, 1, nil) },
        -> { Physics.new_edge_body(world, :static, 0, 0, 1, 1, -1, 0, 2, 0) },
      ],
    },
    "love.physics.newCircleShape" => { "lua_isnoneornil idx" => [-> { Physics::CircleShape.new(1) }, -> { Physics::CircleShape.new(body, 1) }] },
    "love.physics.newRectangleShape" => { "lua_isnoneornil idx" => [-> { Physics::RectangleShape.new(1, 1) }, -> { Physics::RectangleShape.new(body, 1, 1) }] },
    "love.physics.newPolygonShape" => { "lua_isnoneornil idx" => [-> { Physics::PolygonShape.new(*TRIANGLE) }, -> { Physics::PolygonShape.new(body, *TRIANGLE) }] },
    "love.physics.newChainShape" => { "lua_isnoneornil idx" => [-> { Physics::ChainShape.new(false, *TRIANGLE) }, -> { Physics::ChainShape.new(body, false, *TRIANGLE) }] },
    "love.physics.newEdgeShape" => {
      "lua_isnoneornil idx" => [-> { Physics::EdgeShape.new(0, 0, 1, 1) }, -> { Physics::EdgeShape.new(body, 0, 0, 1, 1) }],
      "lua_isnoneornil bodyidx + 5" => [
        -> { Physics::EdgeShape.new(body, 0, 0, 1, 1, nil) },
        -> { Physics::EdgeShape.new(body, 0, 0, 1, 1, -1, 0, 2, 0) },
      ],
    },
    "love.physics.newMotorJoint" => {
      "lua_isnoneornil 3" => [-> { Physics::MotorJoint.new(body, other, nil) }, -> { Physics::MotorJoint.new(body, other, 0.3) }],
    },
    **SOFTNESS.transform_values do |name|
      { "lua_isnoneornil 4" => [-> { Physics.public_send(name, 1, 1, body, nil) }, -> { Physics.public_send(name, 1, 1, body, other) }] }
    end,
    "love.sound.newDecoder" => {
      "lua_isnoneornil 3" => [-> { Lota::Sound::Decoder.new("resources/click.ogg", 4096, nil) }, -> { Lota::Sound::Decoder.new("resources/click.ogg", 4096, :memory) }],
    },
    "love.sound.newSoundData" => {
      "lua_isnoneornil 3" => [-> { Lota::Sound::SoundData.new("resources/click.ogg", 4096, nil) }, -> { Lota::Sound::SoundData.new("resources/click.ogg", 4096, :memory) }],
    },
    "love.touch.getTouches" => { "lua_isnoneornil 1" => [-> { Lota::Touch.touches(nil) }, -> { Lota::Touch.touches(:touchscreen) }] },
    "love.window.setMode" => {
      "lua_isnoneornil 3" => [-> { Lota::Window.set_mode(800, 600, nil) }, -> { Lota::Window.set_mode(800, 600, resizable: false) }],
    },
    "love.window.updateMode" => {
      "lua_isnoneornil idx" => [-> { Lota::Window.update_mode(800, 600, nil) }, -> { Lota::Window.update_mode(nil) }, -> { Lota::Window.update_mode(800, 600) }],
    },
    **DISPLAYS.transform_values do |name|
      { "lua_isnoneornil 1" => [-> { Lota::Window.public_send(name, nil) }, -> { Lota::Window.public_send(name, 1) }] }
    end,
    "love.window.setFullscreen" => {
      "lua_isnoneornil 2" => [-> { Lota::Window.set_fullscreen(false, nil) }, -> { Lota::Window.set_fullscreen(false, :desktop) }],
    },
    "love.window.setPosition" => {
      "lua_isnoneornil 3" => [-> { Lota::Window.position = 10, 10, nil }, -> { Lota::Window.position = 10, 10, 1 }],
    },
    "love.window.toPixels" => { "lua_isnoneornil 2" => [-> { Lota::Window.to_pixels(1, nil) }, -> { Lota::Window.to_pixels(1, 2) }] },
    "love.window.fromPixels" => { "lua_isnoneornil 2" => [-> { Lota::Window.from_pixels(1, nil) }, -> { Lota::Window.from_pixels(1, 2) }] },
    "love.window.showMessageBox" => {
      "lua_isnoneornil 3" => [
        -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", nil) } },
        -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", :info) } },
      ],
      "lua_isnoneornil 4" => [
        -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", ["OK"], nil) } },
        -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", ["OK"], :info) } },
      ],
    },
    # A nil where the settings go leaves no refused filter, so the call that
    # writes one stops at its type, before it shows a dialog.
    "love.window.showFileDialog" => {
      "lua_isnoneornil 3" => [
        -> { refused_type { Lota::Window.show_file_dialog(:forms, -> {}, nil) } },
        -> { Lota::Window.show_file_dialog(:openfile, **REFUSED_FILTERS) { nil } },
        -> { Lota::Window.show_file_dialog(:openfile, title: "forms", **REFUSED_FILTERS) { nil } },
      ],
    },
    "Source:seek" => { "lua_isnoneornil 3" => [-> { source.seek(0, nil) }, -> { source.seek(0, :samples) }] },
    "Source:tell" => { "lua_isnoneornil 2" => [-> { source.tell(nil) }, -> { source.tell(:samples) }] },
    "Source:getDuration" => { "lua_isnoneornil 2" => [-> { source.duration(nil) }, -> { source.duration(:samples) }] },
    "Source:setFilter" => {
      "lua_isnoneornil idx" => [-> { source.set_filter }, -> { source.set_filter(nil) }, -> { source.set_filter(type: :lowpass) }],
    },
    "Source:setEffect" => {
      "lua_isnoneornil idx" => [-> { source.set_effect("cave", nil) }, -> { source.set_effect("cave", type: :lowpass) }],
    },
    "Data:getString" => { "lua_isnoneornil 3" => [-> { bytes.string(0, nil) }, -> { bytes.string(0, 1) }] },
    "File:write" => { "lua_isnoneornil 3" => [-> { written { |to| to.write("love", nil) } }, -> { written { |to| to.write("love", 2) } }] },
    "Buffer:setArrayData" => {
      "lua_isnoneornil 5" => [-> { numbers.set_array_data([1, 2], 1, 1, nil) }, -> { numbers.set_array_data([1, 2], 1, 1, 1) }],
    },
    "Buffer:clear" => { "lua_isnoneornil 2" => [-> { more_numbers.clear(nil) }, -> { more_numbers.clear(0, 4) }] },
    "Mesh:setVertices" => {
      "lua_isnoneornil 4" => [-> { custom.set_vertices([[1, 2]], 1, nil) }, -> { custom.set_vertices([[1, 2]], 1, 1) }],
    },
    "Mesh:attachAttribute" => {
      "lua_isnoneornil 4" => [
        -> { mesh.attach_attribute("VertexPosition", custom, nil) },
        -> { mesh.attach_attribute("VertexPosition", custom, :pervertex) },
      ],
    },
    "Mesh:setVertexMap" => {
      "lua_isnoneornil 2" => [-> { mesh.set_vertex_map(nil) }, -> { mesh.set_vertex_map([1, 2, 3]) }],
    },
    "Mesh:setIndexBuffer" => { "lua_isnoneornil 2" => [-> { mesh.index_buffer = nil }, -> { mesh.index_buffer = indices }] },
    "Mesh:setTexture" => { "lua_isnoneornil 2" => [-> { mesh.texture = nil }, -> { mesh.texture = image }] },
    "Mesh:setDrawRange" => { "lua_isnoneornil 2" => [-> { mesh.draw_range = nil }, -> { mesh.draw_range = 1, 3 }] },
    "ParticleSystem:setEmissionArea" => {
      "lua_isnoneornil 2" => [-> { particles.emission_area = nil }, -> { particles.emission_area = :uniform, 1, 1 }],
    },
    "Quad:setViewport" => {
      "lua_isnoneornil 6" => [-> { quad.viewport = 0, 0, 1, 1, nil }, -> { quad.viewport = 0, 0, 1, 1, 4, 4 }],
    },
    "Shader:send" => {
      "lua_isnoneornil startidx + 2" => [
        -> { uniforms.__send__(:send, "spots", floats(4), 0, nil) },
        -> { uniforms.__send__(:send, "spots", floats(4), 0, 16) },
      ],
    },
    "Shader:sendColor" => {
      "lua_isnoneornil startidx + 2" => [
        -> { uniforms.send_color("tint", floats(4), 0, nil) },
        -> { uniforms.send_color("tint", floats(4), 0, 16) },
      ],
    },
    "SpriteBatch:add" => {
      "lua_isnil startidx" => [-> { batch.add(nil) }, -> { batch.add(quad) }],
      "lua_isnoneornil startidx + 1" => [-> { batch.add(nil, nil) }, -> { batch.add(quad, 1, 2) }],
    },
    "SpriteBatch:set" => {
      "lua_isnil startidx" => [-> { batch.set(1, nil) }, -> { batch.set(1, quad) }],
      "lua_isnoneornil startidx + 1" => [-> { batch.set(1, nil, nil) }, -> { batch.set(1, quad, 1, 2) }],
    },
    "SpriteBatch:addLayer" => {
      "lua_isnil startidx" => [-> { layered.add_layer(1, nil) }, -> { layered.add_layer(1, quad) }],
      "lua_isnoneornil startidx + 1" => [-> { layered.add_layer(1, nil, nil) }, -> { layered.add_layer(1, quad, 1, 2) }],
    },
    "SpriteBatch:setLayer" => {
      "lua_isnil startidx" => [-> { layered.layer = [1, 1, nil] }, -> { layered.layer = [1, 1, quad] }],
      "lua_isnoneornil startidx + 1" => [-> { layered.layer = [1, 1, nil, nil] }, -> { layered.layer = [1, 1, quad, 1, 2] }],
    },
    "SpriteBatch:setDrawRange" => { "lua_isnoneornil 2" => [-> { batch.draw_range = nil }, -> { batch.draw_range = 1, 1 }] },
    **MIPMAPPED.to_h do |love, name|
      ["Texture:#{love}", { "lua_isnoneornil idx" => [-> { image.public_send(name, nil) }, -> { image.public_send(name, 1) }] }]
    end,
    "Texture:setMipmapFilter" => {
      "lua_isnoneornil 2" => [-> { mipmapped.mipmap_filter = nil }, -> { mipmapped.mipmap_filter = :linear }],
    },
    "Texture:setDepthSampleMode" => {
      "lua_isnoneornil 2" => [-> { depth.depth_sample_mode = nil }, -> { depth.depth_sample_mode = :lequal }],
    },
    "Texture:replacePixels" => {
      "lua_isnoneornil 5" => [-> { image.replace_pixels(image_data, 1, 1, nil) }, -> { image.replace_pixels(image_data, 1, 1, 0, 0) }],
    },
    "Texture:newImageData" => {
      "lua_isnoneornil 4" => [-> { canvas.new_image_data(1, 1, nil) }, -> { canvas.new_image_data(1, 1, 0, 0, 4, 4) }],
    },
    "ImageData:encode" => {
      "lua_isnoneornil 3" => [-> { image_data.encode(:png, nil) }, -> { image_data.encode(:png, "forms.png") }],
    },
    "Joystick:setVibration" => {
      "lua_isnoneornil 2" => [-> { with_joystick { |stick| stick.set_vibration(nil) } }, -> { with_joystick { |stick| stick.set_vibration(1, 1) } }],
    },
    "RandomGenerator:setSeed" => {
      "lua_isnoneornil idx + 1" => [-> { generator.seed = 1, nil }, -> { generator.seed = 1, 2 }],
    },
    "Shape:testPoint" => { "lua_isnoneornil 4" => [-> { circle.test_point(0, 0, nil) }, -> { circle.test_point(0, 0, 0, 0, 0) }] },
    "World:update" => { "lua_isnoneornil 3" => [-> { world.update(0.01, nil) }, -> { world.update(0.01, 8, 3) }] },
    "VideoStream:setSync" => { "lua_isnoneornil 2" => [-> { stream.sync = nil }, -> { stream.sync = source }] },
  }.freeze
end
