# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The forms LÖVE chooses in the functions its wrap files share through their
# headers, as test/native/forms.rb lists the others: those that take a file
# by its name, a File, or a FileData, that read text with its colors, that
# read a matrix, and that write a vertex's numbers.
module Forms
  # A vertex of one attribute of each kind whose numbers LÖVE reads with a
  # default: a float, a normalized byte with a sign, and one without.
  NORMALIZED = [
    { format: :floatvec4, location: 0 },
    { format: :snorm8vec4, location: 1 },
    { format: :unorm8vec4, location: 2 },
  ].freeze

  # The numbers of one vertex of NORMALIZED, each nil.
  UNWRITTEN = [nil] * 12

  # The calls of +make+ with a file's name, a File of it, and a Data, under
  # the choices a function that takes a file makes of which it was given.
  def self.filed(name, *choices, &make)
    given = [-> { "resources/#{name}" }, -> { file(name) }, -> { Lota::Filesystem.new_file_data("resources/#{name}").first }]
    calls = with(given, &make)
    choices.to_h { |choice| [choice, calls] }
  end

  # The choices of luax_getfiledata, LÖVE's read of a file for one of its
  # functions.
  READ_AS_FILE_DATA = ["lua_isstring idx", "luax_istype idx File", "luax_istype idx FileData", "luax_getfiledata idx"].freeze
  # And where it takes any Data.
  READ_AS_DATA = ["lua_isstring idx", "luax_istype idx File", "luax_istype idx Data", "luax_getfiledata idx"].freeze

  # The calls of +make+ with text that has a color without alpha, and with a
  # color whose alpha is nil, under the choices luax_checkcoloredstring makes.
  def self.colored(&make)
    calls = [[[1, 0, 0], "a"], [[1, 0, 0, nil], "a"], "a"].map { |text| -> { instance_exec(text, &make) } }
    ["lua_istable idx", "lua_istable element", "luaL_optnumber element"].to_h { |choice| [choice, calls] }
  end

  # The calls of +make+ with NORMALIZED and a vertex of nils, under the reads
  # luax_writebufferdata makes.
  def self.written(&make)
    calls = -> { instance_exec(UNWRITTEN, &make) }
    ["luaL_optnumber", "luax_optnumberclamped", "luax_optnumberclamped01"].to_h { |reader| ["#{reader} startidx + i", calls] }
  end

  # The calls of +make+ with each form of a shader's +source+, under the
  # choices a shader's sources are read by.
  def self.sources_read(source = SHADER, &make)
    calls = with([-> { source }, -> { Lota::Filesystem.new_file_data(source, "a.glsl").first }], &make)
    calls << -> { saved(source) { |file| instance_exec(file, &make) } }
    READ_AS_FILE_DATA.to_h { |choice| [choice, calls] }
  end

  SHARED = {
    "love.audio.newSource" => filed("click.ogg", *READ_AS_DATA.first(3)) { |given| Lota::Audio::Source.new(given, :static) },
    "love.font.newRasterizer" => filed("font.ttf", "luax_getfiledata idx") { |given| Lota::Font::Rasterizer.new(given, 12) },
    "love.font.newTrueTypeRasterizer" => filed("font.ttf", "luax_getfiledata idx") { |given| Lota::Font::TrueTypeRasterizer.new(given, 12) },
    "love.font.newBMFontRasterizer" => { "luax_getfiledata idx" => -> { Lota::Font::BMFontRasterizer.new(bmfont, image_data) } },
    "love.graphics.newShader" => sources_read { |given| Graphics::Shader.new(given) },
    "love.graphics.newComputeShader" => sources_read(COMPUTE) { |given| where_supported { Graphics::ComputeShader.new(given) } },
    "love.graphics.validateShader" => sources_read { |given| Graphics.validate_shader(false, given) },
    "love.graphics.newBuffer" => written { |row| Graphics::Buffer.new(NORMALIZED, [row], vertex: true) },
    "love.graphics.newMesh" => written { |row| Graphics::Mesh.new(NORMALIZED, [row] * 3, :triangles) },
    "love.graphics.newTextBatch" => colored { |parts| Graphics::TextBatch.new(font, parts) },
    "love.graphics.newText" => colored { |parts| Graphics::Text.new(font, parts) },
    "love.graphics.print" => colored { |parts| Graphics.print(parts) },
    "love.graphics.printf" => colored { |parts| Graphics.printf(parts, 0, 0, 9) },
    "love.graphics.setProjection" => {
      "lua_istable idx" => -> { Graphics.projection = [identity] },
      "lua_istable element" => [-> { Graphics.projection = identity }, -> { Graphics.projection = [identity.each_slice(4).to_a] }],
    },
    "love.image.newImageData" => filed("love.png", "lua_isstring idx", "luax_istype idx File", "luax_istype idx Data", "luax_getfile idx") do |given|
      Lota::Image::ImageData.new(given)
    end,
    **{ "love.image.newCompressedData" => -> (given) { Lota::Image::CompressedData.new(given) }, "love.image.isCompressed" => -> (given) { Lota::Image.compressed?(given) } }
      .transform_values { |call| filed("love.dxt1", "lua_isstring idx", "luax_istype idx File", "luax_istype idx Data", "luax_getfile idx", &call) },
    "love.joystick.loadGamepadMappings" => { "luax_getfiledata idx" => -> { Lota::Joystick.load_gamepad_mappings("resources/mappings.txt") } },
    "love.math.newRandomGenerator" => {
      "lua_isnoneornil idx + 1" => [-> { Lota::Math::RandomGenerator.new(1, nil) }, -> { Lota::Math::RandomGenerator.new(1, 2) }],
    },
    "love.sound.newDecoder" => filed("click.ogg", "lua_isstring idx", "luax_istype idx File", "luax_getfiledata idx") do |given|
      Lota::Sound::Decoder.new(given)
    end,
    "love.sound.newSoundData" => filed("click.ogg", "lua_isstring idx", "luax_istype idx File", "luax_getfiledata idx") do |given|
      Lota::Sound::SoundData.new(given)
    end,
    "love.video.newVideoStream" => { "lua_isstring idx" => -> { Lota::Video::VideoStream.new("resources/sample.ogv") } },
    **{
      "ByteData:setFloat" => :float=,
      "ByteData:setDouble" => :double=,
      "ByteData:setInt8" => :int8=,
      "ByteData:setUInt8" => :uint8=,
      "ByteData:setInt16" => :int16=,
      "ByteData:setUInt16" => :uint16=,
      "ByteData:setInt32" => :int32=,
      "ByteData:setUInt32" => :uint32=,
    }.to_h do |love, name|
      calls = [-> { bytes.public_send(name, [0, [1, 2]]) }, -> { bytes.public_send(name, [0, 1, 2]) }]
      [love, { "lua_type 3" => calls, "lua_gettop" => calls }]
    end,
    **{
      "Float" => :float,
      "Double" => :double,
      "Int8" => :int8,
      "UInt8" => :uint8,
      "Int16" => :int16,
      "UInt16" => :uint16,
      "Int32" => :int32,
      "UInt32" => :uint32,
    }.to_h do |love, name|
      ["Data:get#{love}", { "luaL_optinteger 3" => -> { bytes.public_send(name, 0, nil) } }]
    end,
    "Buffer:setArrayData" => written { |row| Graphics::Buffer.new(NORMALIZED, 1, vertex: true).set_array_data([row]) },
    "Mesh:setVertices" => written { |row| Graphics::Mesh.new(NORMALIZED, 3, :triangles).set_vertices([row]) },
    "Mesh:setVertex" => written { |row| Graphics::Mesh.new(NORMALIZED, 3, :triangles).vertex = 1, row },
    "Mesh:setVertexAttribute" => written do |_row|
      mesh = Graphics::Mesh.new(NORMALIZED, 3, :triangles)
      NORMALIZED.each_index { |attribute| mesh.vertex_attribute = 1, attribute + 1, nil, nil, nil, nil }
    end,
    **{
      "TextBatch:set" => -> (parts) { text.set(parts) },
      "TextBatch:setf" => -> (parts) { text.setf(parts, 9, :left) },
      "TextBatch:add" => -> (parts) { text.add(parts) },
      "TextBatch:addf" => -> (parts) { text.addf(parts, 9, :left) },
    }.transform_values { |call| colored(&call) },
  }.freeze
end
