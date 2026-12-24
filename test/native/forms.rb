# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "extra_arguments"

# A call of each form LÖVE's functions choose between by what they are
# given: by an argument's type, by how many there are, or by what a table
# holds. Each is under what chooses it in LÖVE's code, "lua_istable 1" for
# lua_istable(L, 1) and "field sdf" for a table's sdf, which
# test/tasks/bindings/forms_test.rb reads from LÖVE's source
# (tasks/bindings/choices.rb) and compares with these, so a form LÖVE adds
# has no call and fails. A test with two sides has a call for each, and
# "lua_gettop" one for each count. test/native/take_forms.rb makes the calls.
# A String is why it can't make one, and which test does.
module Forms
  # The format of a vertex of one number.
  FLOAT = [{ format: :float, location: 0 }].freeze

  # A vertex attribute that a SpriteBatch takes.
  TINT = { name: "Tint", format: :floatvec4, location: 3 }.freeze

  # What the calls are made on.
  class Things < ExtraArguments::Things
    thing(:font_data) { Lota::Filesystem.new_file_data("resources/font.ttf").first }
    thing(:font_bytes) { Lota::Data::ByteData.new(font_data) }
    thing(:sound_file) { Lota::Filesystem.new_file_data("resources/click.ogg").first }
    thing(:png) { Lota::Filesystem.new_file_data("resources/love.png").first }
    thing(:bmfont) { Lota::Filesystem.new_file_data(<<~FNT, "ab.fnt").first }
      info face="ab" size=8
      common lineHeight=8 base=8 scaleW=4 scaleH=4 pages=1
      page id=0 file="ab.png"
      chars count=1
      char id=65 x=0 y=0 width=2 height=4 xoffset=0 yoffset=0 xadvance=3 page=0
    FNT
    thing(:compressed) { Lota::Data.compress(:data, :zlib, "love") }
    thing(:packed) { Lota::Data.compress(:string, :zlib, "love") }
    thing(:pixel_font) { Lota::Font::ImageRasterizer.new("resources/font-letters-ab.png", "AB") }
    thing(:layers) { Lota::Graphics::ArrayImage.new([image_data, image_data]) }
    thing(:layered) { Lota::Graphics::SpriteBatch.new(layers).tap { |batch| batch.add_layer(1) } }
    thing(:vertices) do
      Lota::Graphics::Buffer.new([{ format: :floatvec2, location: 0 }], [[0, 0], [1, 0], [0, 1]], vertex: true)
    end
    thing(:indices) { Lota::Graphics::Buffer.new(:uint16, [0, 1, 2], index: true) }
    thing(:arguments) { Lota::Graphics::Buffer.new(:uint32, [3, 1, 0, 0, 0], indirectarguments: true) }
    thing(:numbers) { Lota::Graphics::Buffer.new(FLOAT, 4, vertex: true) }
    thing(:custom) do
      Lota::Graphics::Mesh.new([{ format: :floatvec2, location: 0, name: "VertexPosition" }], 3, :triangles)
    end
    thing(:uniforms) do
      Lota::Graphics::Shader.new(<<~GLSL)
        uniform vec2 spots[2];
        uniform mat4 turn;
        uniform vec4 tint;
        vec4 effect(vec4 color, Image image, vec2 at, vec2 screen) {
          return color * tint + vec4(spots[0], spots[1]) + turn[0];
        }
      GLSL
    end
    thing(:cube) { Lota::Graphics::CubeTexture.new(8, canvas: true) }
    # A depth and stencil format the GPU has, chosen as LÖVE chooses one
    # (graphics/Graphics.cpp, setRenderTargets): AMD's Vulkan driver has no
    # depth24stencil8.
    thing(:depth) do
      packed = Lota::Graphics.texture_formats(canvas: true).depth24stencil8
      Lota::Graphics::Canvas.new(8, 8, format: packed ? :depth24stencil8 : :depth32fstencil8)
    end
    thing(:named) do
      Lota::Graphics::Buffer.new([{ name: "VertexPosition", format: :floatvec2, location: 0 }],
        [[0, 0], [1, 0], [0, 1]], vertex: true)
    end
    thing(:threadgroups) { Lota::Graphics::Buffer.new(:uint32, [1, 1, 1], indirectarguments: true) }
    thing(:four_arguments) { Lota::Graphics::Buffer.new(:uint32, [3, 1, 0, 0], indirectarguments: true) }
    thing(:more_numbers) { Lota::Graphics::Buffer.new(FLOAT, 4, vertex: true) }
    thing(:pixels) { Lota::Graphics::Buffer.new([{ format: :unorm8vec4, location: 0 }], 64, vertex: true) }
    thing(:paged) do
      Lota::Image::ImageData.new(4, 4).encode(:png, "ab.png")
      bmfont
    end
    thing(:ruby_file) do
      Lota::Filesystem.write("forms.rb", "1")
      "forms.rb"
    end
    thing(:four_sprites) { Lota::Graphics::SpriteBatch.new(image, 4) }
    thing(:tints) { Lota::Graphics::Buffer.new([TINT], [[1, 0, 0, 1]] * 4, vertex: true) }
    thing(:tinted) { Lota::Graphics::Mesh.new([TINT], 4, :fan) }
    thing(:channel) { Lota::Thread::Channel.new }
    thing(:stream) { Lota::Video::VideoStream.new("resources/sample.ogv") }

    # A File of its own for each call, since a call may read it to its end.
    def file(name) = Lota::Filesystem.open_file("resources/#{name}", :r).first

    # Yields a File open to write, and closes it: LÖVE can't change the save
    # folder while one is open.
    def written
      to = Lota::Filesystem.open_file("forms.txt", :w).first
      yield to
      to.close
    end

    # Yields a File of +text+ in the save folder, and closes it: LÖVE can't
    # change the save folder while one is open.
    def saved(text)
      written { |to| to.write(text) }
      from = Lota::Filesystem.open_file("forms.txt", :r).first
      yield from
    ensure
      from&.close
    end

    # The elements of a 4 by 4 matrix that changes nothing.
    def identity = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]

    # Sets +targets+, sets the window again, and then sets what canvas
    # returned for them.
    def read_back(*targets, **)
      Lota::Graphics.set_canvas(*targets, **)
      set = Lota::Graphics.canvas
      Lota::Graphics.canvas = nil
      Lota::Graphics.canvas = set
    end

    # The source of a compute shader in the form +given+ has: a String, or a
    # FileData.
    def computed(given) = given.is_a?(String) ? COMPUTE : Lota::Filesystem.new_file_data(COMPUTE, "a.glsl").first

    # Makes a call that draws with a shader that makes its own vertices, to a
    # canvas.
    def drawing
      Lota::Graphics.canvas = canvas
      Lota::Graphics.shader = Lota::Graphics::Shader.new(VERTICES)
      yield
    end

    # Makes a call that only some renderers can carry out. LÖVE's refusal
    # comes after Lota has taken the call's form.
    def where_supported
      yield
    rescue RuntimeError => e
      raise unless e.message.match?(/support/i)
    end

    # Yields the id of a finger on the screen, which it lifts afterwards.
    def with_finger
      LotaNativeTest.push_finger("down", 7, [0.5, 0.5, 0, 0, 1])
      Lota::Event.pump
      yield 7
    ensure
      LotaNativeTest.push_finger("up", 7, [0.5, 0.5, 0, 0, 1])
      Lota::Event.pump
    end

    # Yields a joystick SDL makes in software, a gamepad, which it unplugs
    # afterwards.
    def with_joystick
      id = LotaNativeTest.attach_virtual_joystick(true, "Lota forms joystick")
      Lota::Event.pump
      yield Lota::Joystick.joysticks.last
    ensure
      LotaNativeTest.detach_virtual_joystick(id)
      Lota::Event.pump
    end

    # Makes a stencil call where there is a stencil buffer to draw it to.
    def drawing_stencil
      Lota::Graphics.set_canvas([canvas], stencil: true)
      yield
    end

    # Makes a call of a file dialog of no type LÖVE has, which fails for that
    # once Lota has taken the call's form.
    def refused_type
      yield
    rescue ArgumentError => e
      raise unless e.message.start_with?("Invalid file dialog type")
    end

    # Makes a call that shows a dialog, which nobody can answer and which the
    # tests refuse (test/dialog_guard.rb), so it fails once Lota has taken
    # the call's form.
    def refused_dialog
      yield
    rescue RuntimeError
      nil
    end

    # An Array of bytes for +count+ floats.
    def floats(count) = Lota::Data::ByteData.new(count * 4)
  end

  # A call for each field LÖVE reads from a table, which gives +make+ a Hash
  # of that field alone, under the choice that reads it.
  def self.fields(given, &make)
    given.to_h { |name, value| ["field #{name}", -> { instance_exec({ name => value }, &make) }] }
  end

  # The settings LÖVE reads from a texture's table, and a value of each.
  TEXTURE_SETTINGS = {
    canvas: true,
    debugname: "forms",
    format: :rgba8,
    type: :"2d",
    width: 4,
    height: 4,
    layers: 2,
    mipmaps: true,
    mipmapcount: 1,
    linear: true,
    msaa: 0,
    computewrite: false,
    viewformats: [],
    readable: true,
    dpiscale: 1,
  }.freeze

  # The forms of a texture's settings, each given to +make+.
  def self.settings(&make)
    {
      **fields(TEXTURE_SETTINGS, &make),
      "lua_type mipmaps" => [-> { instance_exec({ mipmaps: true }, &make) }, -> { instance_exec({ mipmaps: :none }, &make) }],
      "lua_type viewformats" => -> { instance_exec({ viewformats: [] }, &make) },
      "lua_isnumber dpiscale" => [-> { instance_exec({ dpiscale: 2 }, &make) }, -> { instance_exec({ dpiscale: true }, &make) }],
    }
  end

  # Filters whose pattern SDL refuses, through the dialog's callback, before
  # it shows the dialog (test/native/file_dialog_test.rb).
  REFUSED_FILTERS = {
    filters: { "A" => "t?t" },
  }.freeze

  # The settings LÖVE reads from a file dialog's table, and a value of each.
  DIALOG_SETTINGS = {
    title: "forms",
    acceptlabel: "OK",
    cancellabel: "No",
    defaultname: "forms",
    filters: { "A" => "t?t" },
    multiselect: true,
    attachtowindow: true,
  }.freeze

  # The settings LÖVE reads from a window's table, and a value of each.
  WINDOW_SETTINGS = {
    fullscreentype: :desktop,
    fullscreen: false,
    msaa: 0,
    stencil: true,
    resizable: false,
    minwidth: 1,
    minheight: 1,
    borderless: false,
    centered: true,
    usedpiscale: true,
    depth: false,
    displayindex: 1,
    display: 1,
    highdpi: false,
    vsync: 1,
    x: 10,
    y: 10,
  }.freeze

  # The forms of a window's settings, each given to +make+.
  def self.window(&make)
    {
      **fields(WINDOW_SETTINGS, &make),
      "lua_type depth" => [-> { instance_exec({ depth: 16 }, &make) }, -> { instance_exec({ depth: true }, &make) }],
      "lua_isnumber vsync" => -> { instance_exec({ vsync: 0 }, &make) },
      "lua_isboolean vsync" => -> { instance_exec({ vsync: false }, &make) },
    }
  end

  # The forms with a Transform and with numbers, where LÖVE reads either.
  PLACED = -> (call) { [-> { instance_exec(transform, &call) }, -> { instance_exec(1, 2, 0, 1, 1, &call) }] }

  # The forms of a function that makes a texture of images: a name, a File, a
  # FileData, an ImageData, or a list, and what it makes with no image.
  def self.texture(factory, size, list, lists: nil, one: -> { file("love.png") })
    {
      "lua_type 1" => [-> { factory.new(*size) }, -> { factory.new(instance_exec(&one)) }],
      "lua_istable 1" => [-> { factory.new(instance_exec(&list)) }, -> { factory.new(instance_exec(&one)) }],
      "luax_isarrayoftables 1" => lists && [-> { factory.new(instance_exec(&lists)) }, -> { factory.new(instance_exec(&list)) }],
    }.compact
  end

  # The forms of the settings of +factory+, which makes a texture of +size+.
  def self.sized(factory, *size)
    settings { |setting| factory.new(*size, **setting) }
  end

  # The forms of a font file: its name, a File, or a FileData.
  FONT_FILES = [-> { "resources/font.ttf" }, -> { file("font.ttf") }, -> { font_data }].freeze

  # Each call of +make+ with each of +files+, FONT_FILES among them.
  def self.with(files, &make)
    files.map { |given| -> { instance_exec(instance_exec(&given), &make) } }
  end

  Graphics = Lota::Graphics
  Physics = Lota::Physics
  private_constant :Graphics, :Physics

  SHADER = "vec4 effect(vec4 c, Image i, vec2 t, vec2 s) { return c; }\n"
  VERTEX = "vec4 position(mat4 m, vec4 v) { return m * v; }\n"
  PIXELS = [-> { "resources/font-letters-ab.png" }, -> { file("font-letters-ab.png") }].freeze
  TRIANGLE = [0, 0, 1, 0, 0, 1].freeze
  SENT = [-> { uniforms.__send__(:send, "spots", [1, 2], [3, 4]) }, -> { uniforms.__send__(:send, "spots", floats(4)) }].freeze

  COMPUTE = "layout(local_size_x = 1) in;\nvoid computemain() {}\n"

  # The calls that read a shader's sources.
  def self.sources(&make)
    {
      "lua_isstring i" => -> { instance_exec(SHADER, &make) },
      "luax_cangetfiledata i" => -> { instance_exec(Lota::Filesystem.new_file_data(SHADER, "a.glsl").first, &make) },
      "luax_getfiledata i" => -> { instance_exec(Lota::Filesystem.new_file_data(SHADER, "a.glsl").first, &make) },
      "lua_isstring startidx + 0" => -> { instance_exec(SHADER, &make) },
      "lua_isstring startidx + 1" => -> { instance_exec(VERTEX, SHADER, &make) },
    }
  end

  # The forms of a shader's options, each given to +make+.
  def self.options(&make)
    defines = [["A"], { A: 1 }, { A: true }].map { |given| -> { instance_exec({ defines: given }, &make) } }
    {
      **fields({ defines: { A: 1 }, debugname: "forms", write: false }, &make),
      "lua_istable defines" => defines,
      "lua_type element" => defines,
    }
  end

  # love.touch's functions of a finger, by LÖVE's name.
  TOUCHES = { "getPosition" => :position, "getPressure" => :pressure, "getDeviceType" => :device_type, "isMouse" => :mouse? }.freeze

  # A Joystick's tests of its buttons, by LÖVE's name, each with two
  # buttons it takes.
  BUTTONS = { "isDown" => [:down?, 1, 2], "isGamepadDown" => [:gamepad_down?, :a, :b] }.freeze

  # The forms of a Joystick's test of its buttons, +name+, with the buttons
  # +one+ and +two+.
  def self.pressed(name, one, two)
    {
      "lua_istable 2" => -> { with_joystick { |stick| stick.public_send(name, [one]) } },
      "lua_gettop" => [-> { with_joystick { |stick| stick.public_send(name, one) } }, -> { with_joystick { |stick| stick.public_send(name, one, two) } }],
    }
  end

  # Each function's calls, by the test in LÖVE that chooses the form.
  TYPED = {
    "love.audio.newSource" => {
      "luax_istype 1 SoundData" => -> { Lota::Audio::Source.new(sound) },
      "luax_istype 1 Decoder" => -> { Lota::Audio::Source.new(Lota::Sound::Decoder.new(sound_file)) },
      "luax_cangetdata 1" => with([-> { "resources/click.ogg" }, -> { file("click.ogg") }, -> { sound_file }]) { |given| Lota::Audio::Source.new(given, :static) },
      "lua_gettop" => -> { Lota::Audio::Source.new("resources/click.ogg", :stream, :memory) },
    },
    "love.audio.play" => {
      "lua_istable 1" => -> { Lota::Audio.play([source]) },
      "lua_gettop" => [-> { Lota::Audio.play(source) }, -> { Lota::Audio.play(source, source) }],
    },
    "love.audio.stop" => {
      "lua_istable 1" => -> { Lota::Audio.stop([source]) },
      "lua_gettop" => [-> { Lota::Audio.stop }, -> { Lota::Audio.stop(source) }, -> { Lota::Audio.stop(source, source) }],
    },
    "love.audio.pause" => {
      "lua_istable 1" => -> { Lota::Audio.pause([source]) },
      "lua_gettop" => [-> { Lota::Audio.pause }, -> { Lota::Audio.pause(source) }, -> { Lota::Audio.pause(source, source) }],
    },
    "love.audio.setEffect" => {
      "lua_gettop" => -> { Lota::Audio.set_effect("cave", type: :reverb) },
      "lua_isboolean 2" => -> { Lota::Audio.set_effect("cave", false) },
      "field type" => -> { Lota::Audio.set_effect("cave", type: :reverb) },
      "lua_type type" => -> { Lota::Audio.set_effect("cave", type: "reverb") },
      "lua_isnumber element" => -> { Lota::Audio.set_effect("cave", type: :reverb, gain: 0.5) },
      "lua_isboolean element" => -> { Lota::Audio.set_effect("cave", type: :reverb, highlimit: false) },
      "lua_isstring element" => -> { Lota::Audio.set_effect("wave", type: :ringmodulator, waveform: :sine) },
    },
    "love.data.newByteData" => {
      "luax_istype 1 Data" => -> { Lota::Data::ByteData.new(bytes, 1, 2) },
      "lua_type 1" => [-> { Lota::Data::ByteData.new("love") }, -> { Lota::Data::ByteData.new(4) }],
    },
    "love.data.compress" => {
      "lua_isstring 3" => [-> { Lota::Data.compress(:data, :lz4, "love") }, -> { Lota::Data.compress(:string, :lz4, bytes) }],
    },
    "love.data.decompress" => {
      "luax_istype 2 CompressedData" => -> { Lota::Data.decompress(:string, compressed) },
      "luax_istype 3 Data" => [
        -> { Lota::Data.decompress(:string, :zlib, Lota::Data::ByteData.new(packed)) },
        -> { Lota::Data.decompress(:data, :zlib, packed) },
      ],
    },
    "love.data.encode" => {
      "luax_istype 3 Data" => [-> { Lota::Data.encode(:string, :hex, bytes) }, -> { Lota::Data.encode(:data, :base64, "love", 8) }],
    },
    "love.data.decode" => {
      "luax_istype 3 Data" => [
        -> { Lota::Data.decode(:string, :hex, Lota::Data::ByteData.new("6c6f")) },
        -> { Lota::Data.decode(:data, :hex, "6c6f") },
      ],
    },
    "love.data.hash" => {
      "lua_isstring 3 + narg" => [-> { Lota::Data.hash(:string, :md5, "love") }, -> { Lota::Data.hash(:sha1, bytes) }],
    },
    "love.data.pack" => {
      "luax_istype 1 ByteData" => [-> { Lota::Data.pack(bytes, 4, "<I4", 7) }, -> { Lota::Data.pack(:string, "<I4", 7) }],
    },
    "love.data.unpack" => {
      "luax_istype 2 Data" => [-> { Lota::Data.unpack("<I4", bytes) }, -> { Lota::Data.unpack("<I4", "love", 1) }],
    },
    "love.event.push" => {
      "lua_gettop" => [-> { Lota::Event.push(:test) }, -> { Lota::Event.push(:test, 1, true) }],
      "luax_checkvariant i" => -> { Lota::Event.push(:test, 1, "a", true, [1], bytes, bytes.ffi_pointer) },
    },
    "love.event.quit" => {
      "lua_gettop" => [-> { Lota::Event.quit }, -> { Lota::Event.quit(0, nil, true) }],
      "luax_checkvariant i" => -> { Lota::Event.quit(:restart, [1], bytes, bytes.ffi_pointer) },
    },
    "love.event.restart" => {
      "lua_gettop" => [-> { Lota::Event.restart }, -> { Lota::Event.restart(1, 2) }],
      "luax_checkvariant i" => -> { Lota::Event.restart([1], bytes, bytes.ffi_pointer, -> {}) },
    },
    "love.filesystem.mount" => {
      "luax_istype 1 Data" => -> { Lota::Filesystem.mount(bytes, "a.zip", "at") },
      "luax_istype 1 FileData" => -> { Lota::Filesystem.mount(archive, "at", false) },
      "lua_isstring 3" => -> { Lota::Filesystem.mount(archive, "a.zip", "at") },
      "luax_istype 1 NativeFile" => -> { Lota::Filesystem.mount("missing.zip", "at", true) },
    },
    "love.filesystem.unmount" => {
      "luax_istype 1 Data" => [-> { Lota::Filesystem.unmount(bytes) }, -> { Lota::Filesystem.unmount("missing.zip") }],
    },
    "love.filesystem.read" => {
      "lua_type 2" => [
        -> { Lota::Filesystem.read(:data, "resources/font.ttf", 4) },
        -> { Lota::Filesystem.read("resources/font.ttf", 4) },
      ],
    },
    "love.filesystem.write" => {
      "luax_istype 2 Data" => -> { Lota::Filesystem.write("forms.txt", bytes, 4) },
      "lua_isstring 2" => -> { Lota::Filesystem.write("forms.txt", "love") },
    },
    "love.filesystem.append" => {
      "luax_istype 2 Data" => -> { Lota::Filesystem.append("forms.txt", bytes, 4) },
      "lua_isstring 2" => -> { Lota::Filesystem.append("forms.txt", "love") },
    },
    "love.filesystem.lines" => { "lua_isstring 1" => -> { Lota::Filesystem.lines("resources/test.txt").first } },
    "love.filesystem.getInfo" => {
      "lua_isstring startidx" => [-> { Lota::Filesystem.info("resources", :directory) }, -> { Lota::Filesystem.info("resources") }],
    },
    "love.filesystem.newFileData" => {
      "lua_gettop" => [-> { Lota::Filesystem.new_file_data("resources/font.ttf") }, -> { Lota::Filesystem.new_file_data("a", "a.txt") }],
      "luax_getfiledata 1" => with(FONT_FILES) { |given| Lota::Filesystem.new_file_data(given) },
      "luax_istype 1 Data" => -> { Lota::Filesystem.new_file_data(bytes, "a.txt") },
      "lua_isstring 1" => -> { Lota::Filesystem.new_file_data("a", "a.txt") },
      "luax_getfiledata idx" => -> { Lota::Filesystem.new_file_data(file("font.ttf")) },
    },
    "love.font.newRasterizer" => {
      "lua_type 1" => [-> { Lota::Font::Rasterizer.new }, -> { Lota::Font::Rasterizer.new(12, :mono) }],
      "lua_type 2" => -> { Lota::Font::Rasterizer.new("resources/font.ttf", 12, :mono, 1) },
      "luax_getfiledata 1" => with(FONT_FILES) { |given| Lota::Font::Rasterizer.new(given) },
      "luax_istype 1 Data" => -> { Lota::Font::Rasterizer.new(font_bytes, 12) },
      "lua_istable 2" => [-> { Lota::Font::Rasterizer.new(bmfont, [image_data]) }, -> { Lota::Font::Rasterizer.new(bmfont, image_data, 2) }],
      "lua_type startidx" => [-> { Lota::Font::Rasterizer.new(12, :mono, 2) }, -> { Lota::Font::Rasterizer.new(12, hinting: :mono, dpiscale: 2, sdf: true) }],
      "luax_istype idx File" => -> { Lota::Font::Rasterizer.new(bmfont, file("love.png")) },
      "luax_istype idx FileData" => -> { Lota::Font::Rasterizer.new(bmfont, [png]) },
      **fields({ hinting: :mono, dpiscale: 2, sdf: false }) { |setting| Lota::Font::Rasterizer.new(12, **setting) },
    },
    "love.font.newTrueTypeRasterizer" => {
      "lua_type 1" => [-> { Lota::Font::TrueTypeRasterizer.new }, -> { Lota::Font::TrueTypeRasterizer.new(12) }],
      "luax_istype 1 Data" => -> { Lota::Font::TrueTypeRasterizer.new(font_bytes, 12) },
      "luax_getfiledata 1" => with(FONT_FILES) { |given| Lota::Font::TrueTypeRasterizer.new(given, 12) },
      "lua_type startidx" => [-> { Lota::Font::TrueTypeRasterizer.new(12, :mono, 2) }, -> { Lota::Font::TrueTypeRasterizer.new(font_data, 12, sdf: true) }],
      **fields({ hinting: :mono, dpiscale: 2, sdf: false }) { |setting| Lota::Font::TrueTypeRasterizer.new(12, **setting) },
    },
    "love.font.newBMFontRasterizer" => {
      "luax_getfiledata 1" => -> { Lota::Font::BMFontRasterizer.new(bmfont, image_data) },
      "lua_istable 2" => [-> { Lota::Font::BMFontRasterizer.new(bmfont, [image_data], 2) }, -> { Lota::Font::BMFontRasterizer.new(bmfont, image_data) }],
      "lua_type 1" => -> { Lota::Font::BMFontRasterizer.new(bmfont, "resources/love.png") },
      "luax_istype idx File" => -> { Lota::Font::BMFontRasterizer.new(bmfont, file("love.png")) },
      "luax_istype idx FileData" => -> { Lota::Font::BMFontRasterizer.new(bmfont, png) },
    },
    "love.font.newImageRasterizer" => {
      "lua_type 1" => -> { Lota::Font::ImageRasterizer.new("resources/font-letters-ab.png", "AB", 1, 2) },
      "luax_istype idx File" => -> { Lota::Font::ImageRasterizer.new(file("font-letters-ab.png"), "AB") },
      "luax_istype idx FileData" => -> { Lota::Font::ImageRasterizer.new(Lota::Filesystem.new_file_data("resources/font-letters-ab.png").first, "AB") },
    },
    "love.font.newGlyphData" => {
      "lua_type 2" => [-> { Lota::Font::GlyphData.new(rasterizer, "a") }, -> { Lota::Font::GlyphData.new(rasterizer, 97) }],
    },
    "love.graphics.clear" => {
      "lua_type 1" => [-> { Graphics.clear([0, 0, 0, 1]) }, -> { Graphics.clear(true) }, -> { Graphics.clear(0, 0, 0) }, -> { Graphics.clear(nil) }],
      "lua_gettop" => [-> { Graphics.clear }, -> { Graphics.clear([0, 0, 0], [1, 1, 1]) }],
      "lua_type i + 1" => [-> { Graphics.clear([0, 0, 0], 0, 1) }, -> { Graphics.clear([0, 0, 0], nil, []) }],
      "lua_type startidx" => [-> { Graphics.clear(0, 0, 0, 1, 1) }, -> { Graphics.clear(false, true) }],
      "lua_type startidx + 1" => [-> { Graphics.clear(0, 0, 0, 1, 1, 0.5) }, -> { Graphics.clear(false, 1, false) }],
    },
    "love.graphics.discard" => {
      "lua_istable 1" => [-> { Graphics.discard([true, false], true) }, -> { Graphics.discard(false) }],
    },
    "love.graphics.newCanvas" => {
      "lua_istable 1" => [-> { Graphics::Canvas.new(width: 4, height: 4) }, -> { Graphics::Canvas.new(4, 4, dpiscale: 1) }],
      "lua_isnumber 3" => -> { Graphics::Canvas.new(4, 4, 2) },
      **sized(Graphics::Canvas, 4, 4),
    },
    "love.graphics.newTexture" => {
      **texture(Graphics::Texture, [4, 4], -> { [image_data] }),
      "lua_type 3" => -> { Graphics::Texture.new(4, 4, 2, format: :rgba8) },
      **sized(Graphics::Texture, 4, 4),
    },
    "love.graphics.newImage" => {
      **texture(Graphics::Image, [4, 4], -> { ["resources/love.png"] }),
      "lua_type 3" => -> { Graphics::Image.new(4, 4, 2) },
      **sized(Graphics::Image, 4, 4),
    },
    "love.graphics.newCubeTexture" => {
      **texture(Graphics::CubeTexture, [4], -> { [image_data] * 6 }, lists: -> { [[image_data]] * 6 }, one: -> { file("cubemap.png") }),
      **sized(Graphics::CubeTexture, 4),
    },
    "love.graphics.newCubeImage" => {
      **texture(Graphics::CubeImage, [4], -> { [image_data] * 6 }, lists: -> { [[image_data]] * 6 }, one: -> { file("cubemap.png") }),
      **sized(Graphics::CubeImage, 4),
    },
    "love.graphics.newArrayTexture" => {
      **texture(Graphics::ArrayTexture, [4, 4, 2], -> { [image_data] * 2 }, lists: -> { [[image_data]] }),
      **sized(Graphics::ArrayTexture, 4, 4, 2),
    },
    "love.graphics.newArrayImage" => {
      **texture(Graphics::ArrayImage, [4, 4, 2], -> { [image_data] * 2 }, lists: -> { [[image_data]] }),
      **sized(Graphics::ArrayImage, 4, 4, 2),
    },
    "love.graphics.newVolumeTexture" => {
      **texture(Graphics::VolumeTexture, [4, 4, 2], -> { [image_data] * 2 }, lists: -> { [[image_data]] }, one: -> { image_data }),
      **sized(Graphics::VolumeTexture, 4, 4, 2),
    },
    "love.graphics.newVolumeImage" => {
      **texture(Graphics::VolumeImage, [4, 4, 2], -> { [image_data] * 2 }, lists: -> { [[image_data]] }, one: -> { image_data }),
      **sized(Graphics::VolumeImage, 4, 4, 2),
    },
    "love.graphics.newTextureView" => fields(
      { format: :rgba8, type: :"2d", mipmapstart: 1, mipmapcount: 1, layerstart: 1, layers: 1, debugname: "forms" },
    ) { |setting| Graphics::TextureView.new(canvas, **setting) },
    "love.graphics.newQuad" => {
      "luax_istype 5 Texture" => -> { Graphics::Quad.new(0, 0, 1, 1, image) },
      "luax_istype 6 Texture" => [
        -> { Graphics::Quad.new(0, 0, 1, 1, 2, layers) },
        -> { Graphics::Quad.new(0, 0, 1, 1, 4, 4) },
        -> { Graphics::Quad.new(0, 0, 1, 1, 2, 4, 4) },
      ],
    },
    "love.graphics.newFont" => {
      "luax_istype 1 Rasterizer" => -> { Graphics::Font.new(rasterizer) },
      "lua_gettop" => [
        -> { Graphics::Font.new },
        -> { Graphics::Font.new(12, :mono, 1) },
        -> { Graphics::Font.new(font_bytes, 12, hinting: :mono) },
        -> { Graphics::Font.new(bmfont, [image_data], 1) },
        *with(FONT_FILES) { |given| Graphics::Font.new(given) },
      ],
    },
    "love.graphics.setNewFont" => {
      "luax_istype 1 Rasterizer" => -> { Graphics.set_new_font(rasterizer) },
      "lua_gettop" => [-> { Graphics.set_new_font }, -> { Graphics.set_new_font("resources/font.ttf", 12, :mono, 1) }],
    },
    "love.graphics.newImageFont" => {
      "luax_istype 1 Rasterizer" => -> { Graphics::ImageFont.new(pixel_font) },
      "lua_gettop" => with(PIXELS) { |given| Graphics::ImageFont.new(given, "AB", 1, 1) },
    },
    "love.graphics.newSpriteBatch" => {
      "lua_gettop" => [-> { Graphics::SpriteBatch.new(image) }, -> { Graphics::SpriteBatch.new(image, 4, :static) }],
    },
    "love.graphics.newShader" => {
      **sources { |*given| Graphics::Shader.new(*given, defines: { A: 1 }, debugname: "forms") },
      **options { |option| Graphics::Shader.new(SHADER, **option) },
    },
    "love.graphics.validateShader" => {
      **sources { |*given| Graphics.validate_shader(false, *given) },
      **options { |option| Graphics.validate_shader(false, SHADER, **option) },
    },
    "love.graphics.newBuffer" => {
      "lua_type idx" => [-> { Graphics::Buffer.new(FLOAT, 4, vertex: true) }, -> { vertices }],
      "luax_istype idx Data" => -> { Graphics::Buffer.new(FLOAT, floats(4), vertex: true) },
      "lua_istable idx" => [-> { Graphics::Buffer.new(FLOAT, [1, 2], vertex: true) }, -> { vertices }],
      "lua_istable element" => [-> { Graphics::Buffer.new(FLOAT, [1, 2], vertex: true) }, -> { Graphics::Buffer.new(FLOAT, [[1], [2]], vertex: true) }],
      "field vertex" => -> { Graphics::Buffer.new(FLOAT, 4, vertex: true) },
      "field index" => -> { Graphics::Buffer.new(:uint16, [0, 1, 2], index: true) },
      "field texel" => -> { Graphics::Buffer.new(FLOAT, 4, texel: true) },
      "field shaderstorage" => -> { where_supported { Graphics::Buffer.new(FLOAT, 4, shaderstorage: true) } },
      "field indirectarguments" => -> { where_supported { Graphics::Buffer.new(:uint32, 5, indirectarguments: true) } },
      **fields({ usage: :dynamic, debugname: "forms" }) { |setting| Graphics::Buffer.new(FLOAT, 4, vertex: true, **setting) },
      **fields({ format: :float, name: "mass", location: 0 }) do |field|
        Graphics::Buffer.new([{ format: :float, location: 0 }.merge(field)], 4, vertex: true)
      end,
      "field arraylength" => -> { where_supported { Graphics::Buffer.new([{ name: "a", format: :float, arraylength: 2 }], 1, shaderstorage: true) } },
      "lua_type name" => -> { Graphics::Buffer.new([{ name: "mass", format: :float, location: 0 }], 4, vertex: true) },
      "lua_type format" => -> { Graphics::Buffer.new([{ format: "float", location: 0 }], 4, vertex: true) },
      "lua_type location" => -> { Graphics::Buffer.new([{ format: :float, location: 1 }], 4, vertex: true) },
    },
    "love.graphics.newMesh" => {
      "lua_type 1" => [-> { Graphics::Mesh.new([TRIANGLE.first(2)] * 3, :triangles) }, -> { Graphics::Mesh.new(3, :fan, :static) }],
      "lua_type 2" => -> { Graphics::Mesh.new([{ format: :float, location: 0 }], [[1], [2], [3]], :triangles, :stream) },
      "lua_type idx" => -> { Graphics::Mesh.new([{ buffer: vertices, location: 0 }], :triangles) },
      "lua_isnumber 2" => -> { Graphics::Mesh.new([{ format: :float, location: 0 }], 3, :triangles) },
      "luax_istype 2 Data" => -> { Graphics::Mesh.new([{ format: :float, location: 0 }], floats(3), :triangles) },
      "lua_istable 1" => -> { Graphics::Mesh.new([["VertexPosition", "float", 2]], [[0, 0]] * 3, :triangles) },
      "lua_type element" => -> { Graphics::Mesh.new([[0, 0]] * 3, :triangles) },
      "lua_istable element" => [-> { Graphics::Mesh.new([{ format: :float, location: 0 }], [[1], [2], [3]], :triangles) }, -> { Graphics::Mesh.new([{ format: :float, location: 0 }], 3, :triangles) }],
      "luax_istype buffer" => -> { Graphics::Mesh.new([{ buffer: named, location: 0 }], :triangles) },
      **fields({ buffer: nil, location: 0, step: :pervertex, locationinbuffer: 0, startindex: 1 }) do |field|
        Graphics::Mesh.new([{ buffer: named, location: 0 }.merge(field.compact)], :triangles)
      end,
      "field name" => -> { Graphics::Mesh.new([{ buffer: named, location: 0, name: "VertexPosition" }], :triangles) },
      "field nameinbuffer" => -> { Graphics::Mesh.new([{ buffer: named, location: 0, nameinbuffer: "VertexPosition" }], :triangles) },
      "field format" => -> { Graphics::Mesh.new([{ format: :float, location: 0 }], 3, :triangles) },
      "field arraylength" => -> { Graphics::Mesh.new([{ format: :float, location: 0, arraylength: 0 }], 3, :triangles) },
      "lua_type name" => -> { Graphics::Mesh.new([{ format: :float, name: "mass", location: 0 }], 3, :triangles) },
      "lua_type format" => -> { Graphics::Mesh.new([{ format: "float", location: 0 }], 3, :triangles) },
      "lua_type location" => -> { Graphics::Mesh.new([{ format: :float, location: 1 }], 3, :triangles) },
    },
    "love.graphics.newTextBatch" => {
      "luax_checkcoloredstring 2" => [-> { Graphics::TextBatch.new(font, "a") }, -> { Graphics::TextBatch.new(font, [[1, 0, 0], "a"]) }],
    },
    "love.graphics.newText" => {
      "luax_checkcoloredstring 2" => [-> { Graphics::Text.new(font, "a") }, -> { Graphics::Text.new(font, [[1, 0, 0], "a"]) }],
    },
    "love.graphics.readbackTexture" => {
      "lua_type 2" => [-> { Graphics.readback_texture(canvas, 1, 1, 0, 0, 1, 1, image_data, 1, 1) }, -> { Graphics.readback_texture(canvas) }],
    },
    "love.graphics.readbackTextureAsync" => {
      "lua_type 2" => [-> { Graphics.readback_texture_async(canvas, 1, 1) }, -> { Graphics.readback_texture_async(canvas) }],
    },
    "love.graphics.setCanvas" => {
      "lua_istable 1" => [
        -> { Graphics.set_canvas([canvas], stencil: true) },
        -> { Graphics.set_canvas([[canvas, { mipmap: 1 }]]) },
        -> { Graphics.canvas = canvas },
        -> { Graphics.canvas = nil },
        # What canvas returns is a form set_canvas takes back.
        -> { read_back(Graphics::Canvas.new(8, 8, 2), 2) },
        -> { read_back([[cube, { face: 2 }]]) },
        -> { read_back(canvas, Graphics::Canvas.new(8, 8), depth: true, stencil: true) },
        -> { read_back([canvas], depthstencil: depth) },
        -> { read_back([[Graphics::Canvas.new(8, 8, 2), { layer: 2, mipmap: 1 }]], depthstencil: true) },
      ],
      "lua_istable element" => [-> { Graphics.set_canvas([canvas]) }, -> { Graphics.set_canvas([[canvas]]) }],
      "field shaderlayer" => -> { where_supported { Graphics.set_canvas([Graphics::Canvas.new(8, 8, 2)], shaderlayer: true) } },
      "field depthstencil" => -> { Graphics.set_canvas([canvas], depthstencil: depth) },
      "lua_type depthstencil" => [
        -> { Graphics.set_canvas([canvas], depthstencil: true) },
        -> { Graphics.set_canvas([canvas], depthstencil: depth) },
        -> { Graphics.set_canvas([canvas], depthstencil: [depth, { mipmap: 1 }]) },
      ],
      "field depth" => -> { Graphics.set_canvas([canvas], depth: true) },
      "field stencil" => -> { Graphics.set_canvas([canvas], stencil: true) },
      "field layer" => -> { Graphics.set_canvas([[Graphics::Canvas.new(4, 4, 2), { layer: 1 }]]) },
      "field face" => -> { Graphics.set_canvas([[cube, { face: 1 }]]) },
      "field mipmap" => -> { Graphics.set_canvas([[canvas, { mipmap: 1 }]]) },
      "lua_gettop" => [-> { Graphics.set_canvas(canvas, Graphics::Canvas.new(8, 8)) }, -> { Graphics.set_canvas }],
      "lua_isnumber i + 1" => [-> { Graphics.set_canvas(canvas, 1) }, -> { Graphics.set_canvas(Graphics::Canvas.new(4, 4, 2), 2) }, -> { Graphics.set_canvas }],
    },
    "love.graphics.getTextureFormats" => fields(
      { canvas: true, computewrite: false, shaderatomics: false, readable: true },
    ) { |setting| Graphics.texture_formats(canvas: true, **setting) },
    "love.graphics.setColor" => { "lua_istable 1" => [-> { Graphics.color = [1, 1, 1] }, -> { Graphics.color = 1, 1, 1, 1 }] },
    "love.graphics.setBackgroundColor" => {
      "lua_istable 1" => [-> { Graphics.background_color = [0, 0, 0] }, -> { Graphics.background_color = 0, 0, 0, 1 }],
    },
    "love.graphics.setColorMask" => {
      "lua_gettop" => [-> { Graphics.color_mask = false }, -> { Graphics.color_mask = true, false, true, false }, -> { Graphics.color_mask = nil }],
    },
    "love.graphics.setBlendState" => {
      "lua_gettop" => [
        -> { Graphics.blend_state = :add, :one, :zero },
        -> { Graphics.blend_state = :add, :add, :one, :one, :zero, :zero },
        -> { Graphics.blend_state = nil },
        -> { Graphics.blend_mode = :alpha },
      ],
    },
    "love.graphics.captureScreenshot" => {
      "lua_isfunction 1" => [-> { Graphics.capture_screenshot { |_image| nil } }, -> { Graphics.capture_screenshot(-> (_image) {}) }],
      "lua_isstring 1" => -> { Graphics.capture_screenshot("forms.png") },
      "luax_istype 1 Channel" => -> { Graphics.capture_screenshot(Lota::Thread::Channel.new) },
    },
    "love.graphics.draw" => {
      "luax_istype 2 Quad" => PLACED.call(-> (*placement) { Graphics.draw(image, quad, *placement) }),
      "luax_checkstandardtransform startidx" => [
        *PLACED.call(-> (*placement) { [image, batch, text, mesh, particles, video].each { |each| Graphics.draw(each, *placement) } }),
        -> { Graphics.draw(image) },
      ],
    },
    "love.graphics.drawLayer" => {
      "luax_istype startidx Quad" => PLACED.call(-> (*placement) { Graphics.draw_layer(layers, 1, quad, *placement) }),
      "luax_checkstandardtransform startidx" => PLACED.call(-> (*placement) { Graphics.draw_layer(layers, 2, *placement) }),
    },
    "love.graphics.drawInstanced" => {
      "luax_checkstandardtransform 3" => PLACED.call(-> (*placement) { Graphics.draw_instanced(mesh, 2, *placement) }),
    },
    "love.graphics.drawFromShader" => {
      "luax_istype 1 Buffer" => [
        -> { drawing { Graphics.draw_from_shader(:triangles, 3) } },
        -> { drawing { Graphics.draw_from_shader(indices, 3) } },
      ],
    },
    "love.graphics.drawFromShaderIndirect" => {
      "luax_istype 1 Buffer" => [
        -> { drawing { where_supported { Graphics.draw_from_shader_indirect(:triangles, four_arguments) } } },
        -> { drawing { where_supported { Graphics.draw_from_shader_indirect(indices, arguments) } } },
      ],
    },
    "love.graphics.drawIndirect" => {
      "luax_checkstandardtransform 4" => PLACED.call(-> (*placement) { where_supported { Graphics.draw_indirect(mesh, four_arguments, 1, *placement) } }),
    },
    "love.graphics.print" => {
      "luax_checkcoloredstring 1" => [-> { Graphics.print("a") }, -> { Graphics.print([[1, 0, 0], "a", [0, 1, 0, 1], "b"]) }, -> { Graphics.print(7) }],
      "luax_istype 2 Font" => -> { Graphics.print("a", font) },
      "luax_checkstandardtransform 3" => PLACED.call(-> (*placement) { Graphics.print("a", font, *placement) }),
      "luax_checkstandardtransform 2" => PLACED.call(-> (*placement) { Graphics.print("a", *placement) }),
    },
    "love.graphics.printf" => {
      "luax_checkcoloredstring 1" => [-> { Graphics.printf("a", 0, 0, 9) }, -> { Graphics.printf([[1, 0, 0], "a"], 0, 0, 9) }],
      "luax_istype startidx Font" => [-> { Graphics.printf("a", font, 0, 0, 9, :center, 0, 1) }, -> { Graphics.printf("a", 0, 0, 9, :right) }],
      "luax_istype startidx Transform" => [-> { Graphics.printf("a", transform, 9, :left) }, -> { Graphics.printf("a", font, transform, 9) }],
    },
    "love.graphics.setScissor" => {
      "lua_gettop" => [-> { Graphics.scissor = 0, 0, 4, 4 }, -> { Graphics.scissor = nil, nil, nil, nil }, -> { Graphics.scissor = nil }],
    },
    "love.graphics.setStencilMode" => {
      "lua_gettop" => [-> { Graphics.stencil_mode = :draw, 1 }, -> { Graphics.stencil_mode = nil }],
    },
    "love.graphics.setStencilState" => {
      "lua_gettop" => [-> { Graphics.stencil_state = :keep, :equal, 1, 255, 255 }, -> { Graphics.stencil_state = nil }],
    },
    "love.graphics.points" => {
      "lua_gettop" => -> { Graphics.points(1, 2, 3, 4) },
      "lua_istable 1" => [-> { Graphics.points([1, 2]) }, -> { Graphics.points([[1, 2, 1, 0, 0, 1], [3, 4]]) }],
      "lua_istable element" => [-> { Graphics.points([1, 2]) }, -> { Graphics.points([[1, 2]]) }],
    },
    "love.graphics.line" => {
      "lua_gettop" => -> { Graphics.line(1, 2, 3, 4) },
      "lua_type 1" => -> { Graphics.line([1, 2, 3, 4]) },
    },
    "love.graphics.arc" => {
      "lua_type 2" => [-> { Graphics.arc(:fill, :open, 1, 1, 1, 0, 1, 8) }, -> { Graphics.arc(:line, 1, 1, 1, 0, 1) }],
    },
    "love.graphics.polygon" => {
      "lua_gettop" => -> { Graphics.polygon(:fill, *TRIANGLE) },
      "lua_istable 2" => -> { Graphics.polygon(:line, TRIANGLE) },
    },
    "love.graphics.push" => {
      "luax_istype 2 Transform" => [-> { Graphics.push(:all, transform) { nil } }, -> { Graphics.push { nil } }],
    },
    "love.graphics.applyTransform" => {
      "luax_checkstandardtransform 1" => PLACED.call(-> (*placement) { Graphics.apply_transform(*placement) }),
    },
    "love.graphics.replaceTransform" => {
      "luax_checkstandardtransform 1" => PLACED.call(-> (*placement) { Graphics.replace_transform(*placement) }),
    },
    "love.graphics.setProjection" => {
      "luax_istype 1 Transform" => -> { Graphics.projection = transform },
      "lua_type idx" => [-> { Graphics.projection = [:column, *identity] }, -> { Graphics.projection = identity }],
      "luax_checkmatrix idx" => [-> { Graphics.projection = [identity] }, -> { Graphics.projection = [identity.each_slice(4).to_a] }],
    },
    "love.graphics.getCanvasFormats" => { "lua_type 1" => [-> { Graphics.canvas_formats }, -> { Graphics.canvas_formats(true) }] },
    "love.image.newImageData" => {
      "lua_isnumber 1" => -> { Lota::Image::ImageData.new(1, 1, :rgba8, "love") },
      "luax_istype 4 Data" => -> { Lota::Image::ImageData.new(1, 1, :rgba8, floats(1)) },
      "luax_cangetdata 1" => with([-> { "resources/love.png" }, -> { file("love.png") }, -> { png }, -> { Lota::Data::ByteData.new(png) }]) { |given| Lota::Image::ImageData.new(given) },
      "luax_getdata 1" => -> { Lota::Image::ImageData.new(png) },
    },
    "love.image.newCompressedData" => {
      "luax_getdata 1" => with([-> { "resources/love.dxt1" }, -> { file("love.dxt1") }]) { |given| Lota::Image::CompressedData.new(given) },
    },
    "love.image.isCompressed" => {
      "luax_getdata 1" => with([-> { "resources/love.dxt1" }, -> { file("love.dxt1") }, -> { bytes }]) { |given| Lota::Image.compressed?(given) },
    },
    "love.joystick.loadGamepadMappings" => {
      "luax_getfiledata 1" => -> { Lota::Joystick.load_gamepad_mappings("resources/mappings.txt") },
    },
    "love.keyboard.setTextInput" => {
      "lua_gettop" => [-> { Lota::Keyboard.text_input = true, 0, 0, 1, 1 }, -> { Lota::Keyboard.text_input = false }],
    },
    "love.keyboard.isDown" => {
      "lua_istable 1" => -> { Lota::Keyboard.down?(%i[a b]) },
      "lua_gettop" => -> { Lota::Keyboard.down?(:a, :b) },
    },
    "love.keyboard.isScancodeDown" => {
      "lua_istable 1" => -> { Lota::Keyboard.scancode_down?(%i[a b]) },
      "lua_gettop" => -> { Lota::Keyboard.scancode_down?(:a, :b) },
    },
    "love.math.newRandomGenerator" => {
      "lua_gettop" => [-> { Lota::Math::RandomGenerator.new }, -> { Lota::Math::RandomGenerator.new(1) }, -> { Lota::Math::RandomGenerator.new(1, 2) }],
    },
    "love.math.newBezierCurve" => {
      "lua_istable 1" => -> { Lota::Math::BezierCurve.new(TRIANGLE) },
      "lua_gettop" => -> { Lota::Math::BezierCurve.new(*TRIANGLE) },
    },
    "love.math.triangulate" => {
      "lua_istable 1" => -> { Lota::Math.triangulate(TRIANGLE) },
      "lua_gettop" => -> { Lota::Math.triangulate(*TRIANGLE) },
    },
    "love.math.isConvex" => {
      "lua_istable 1" => -> { Lota::Math.convex?(TRIANGLE) },
      "lua_gettop" => -> { Lota::Math.convex?(*TRIANGLE) },
    },
    "love.math.gammaToLinear" => {
      "lua_istable 1" => -> { Lota::Math.gamma_to_linear([1, 0.5, 0, 1]) },
      "lua_gettop" => [-> { Lota::Math.gamma_to_linear(0.5) }, -> { Lota::Math.gamma_to_linear(1, 0.5, 0, 1) }],
    },
    "love.math.linearToGamma" => {
      "lua_istable 1" => -> { Lota::Math.linear_to_gamma([1, 0.5, 0, 1]) },
      "lua_gettop" => [-> { Lota::Math.linear_to_gamma(0.5) }, -> { Lota::Math.linear_to_gamma(1, 0.5, 0, 1) }],
    },
    **{ "love.math.noise" => :noise, "love.math.perlinNoise" => :perlin_noise, "love.math.simplexNoise" => :simplex_noise }
      .transform_values { |name| { "lua_gettop" => (1..4).map { |count| -> { Lota::Math.public_send(name, *Array.new(count, 0.5)) } } } },
    "love.mouse.newCursor" => {
      "lua_istable 1" => [-> { Lota::Mouse::Cursor.new([image_data], 1, 1) }, -> { Lota::Mouse::Cursor.new(image_data) }],
      "lua_isstring 1" => -> { Lota::Mouse::Cursor.new("resources/love.png") },
      "luax_istype 1 File" => -> { Lota::Mouse::Cursor.new(file("love.png")) },
      "luax_istype 1 FileData" => -> { Lota::Mouse::Cursor.new(png) },
      "luax_istype element" => [-> { Lota::Mouse::Cursor.new([image_data]) }, -> { Lota::Mouse::Cursor.new([file("love.png")]) }, -> { Lota::Mouse::Cursor.new([png]) }],
      "lua_isstring element" => -> { Lota::Mouse::Cursor.new(["resources/love.png"]) },
    },
    "love.mouse.isDown" => { "lua_istable 1" => -> { Lota::Mouse.down?([1, 2]) }, "lua_gettop" => -> { Lota::Mouse.down?(1, 2) } },
    "love.physics.newPolygonBody" => {
      "lua_gettop" => -> { Physics.new_polygon_body(world, :static, *TRIANGLE) },
      "lua_istable 3" => -> { Physics.new_polygon_body(world, :static, TRIANGLE) },
    },
    "love.physics.newChainBody" => {
      "lua_gettop" => -> { Physics.new_chain_body(world, :static, false, *TRIANGLE) },
      "lua_istable 4" => -> { Physics.new_chain_body(world, :static, false, TRIANGLE) },
    },
    "love.physics.newCircleShape" => {
      "luax_optbodyforshape 1" => -> { Physics::CircleShape.new(1) },
      "lua_gettop" => [-> { Physics::CircleShape.new(body, 1) }, -> { Physics::CircleShape.new(body, 0, 0, 1) }],
      "luax_istype idx Object" => -> { Physics::CircleShape.new(body, 1) },
    },
    "love.physics.newRectangleShape" => {
      "luax_optbodyforshape 1" => -> { Physics::RectangleShape.new(1, 1) },
      "lua_gettop" => [
        -> { Physics::RectangleShape.new(body, 1, 1) },
        -> { Physics::RectangleShape.new(body, 0, 0, 1, 1) },
        -> { Physics::RectangleShape.new(body, 0, 0, 1, 1, 1) },
      ],
      "luax_istype idx Object" => -> { Physics::RectangleShape.new(body, 1, 1) },
    },
    "love.physics.newPolygonShape" => {
      "luax_optbodyforshape 1" => -> { Physics::PolygonShape.new(*TRIANGLE) },
      "lua_gettop" => -> { Physics::PolygonShape.new(body, *TRIANGLE) },
      "lua_istable bodyidx + 1" => [-> { Physics::PolygonShape.new(body, TRIANGLE) }, -> { Physics::PolygonShape.new(TRIANGLE) }],
      "luax_istype idx Object" => -> { Physics::PolygonShape.new(body, TRIANGLE) },
    },
    "love.physics.newEdgeShape" => {
      "luax_optbodyforshape 1" => -> { Physics::EdgeShape.new(0, 0, 1, 1) },
      "luax_istype idx Object" => [-> { Physics::EdgeShape.new(body, 0, 0, 1, 1) }, -> { Physics::EdgeShape.new(body, 0, 0, 1, 1, -1, 0, 2, 0) }],
    },
    "love.physics.newChainShape" => {
      "luax_optbodyforshape 1" => -> { Physics::ChainShape.new(false, *TRIANGLE) },
      "lua_gettop" => -> { Physics::ChainShape.new(body, false, *TRIANGLE) },
      "lua_istable bodyidx + 2" => [-> { Physics::ChainShape.new(body, true, TRIANGLE) }, -> { Physics::ChainShape.new(false, TRIANGLE) }],
      "luax_istype idx Object" => -> { Physics::ChainShape.new(body, false, TRIANGLE) },
    },
    "love.physics.newRevoluteJoint" => {
      "lua_gettop" => [
        -> { Physics::RevoluteJoint.new(body, other, 0, 0, true) },
        -> { Physics::RevoluteJoint.new(body, other, 0, 0, 1, 1, true) },
        -> { Physics::RevoluteJoint.new(body, other, 0, 0, 1, 1, true, 0.5) },
      ],
    },
    "love.physics.newWeldJoint" => {
      "lua_gettop" => [
        -> { Physics::WeldJoint.new(body, other, 0, 0, true) },
        -> { Physics::WeldJoint.new(body, other, 0, 0, 1, 1, true) },
        -> { Physics::WeldJoint.new(body, other, 0, 0, 1, 1, true, 0.5) },
      ],
    },
    "love.physics.newPrismaticJoint" => {
      "lua_gettop" => [
        -> { Physics::PrismaticJoint.new(body, other, 0, 0, 1, 0, true) },
        -> { Physics::PrismaticJoint.new(body, other, 0, 0, 1, 1, 1, 0, true) },
        -> { Physics::PrismaticJoint.new(body, other, 0, 0, 1, 1, 1, 0, true, 0.5) },
      ],
    },
    "love.physics.newFrictionJoint" => {
      "lua_gettop" => [-> { Physics::FrictionJoint.new(body, other, 0, 0, true) }, -> { Physics::FrictionJoint.new(body, other, 0, 0, 1, 1, true) }],
    },
    "love.physics.newWheelJoint" => {
      "lua_gettop" => [-> { Physics::WheelJoint.new(body, other, 0, 0, 1, 0, true) }, -> { Physics::WheelJoint.new(body, other, 0, 0, 1, 1, 1, 0, true) }],
    },
    "love.sound.newDecoder" => {
      "luax_cangetfile 1" => with([-> { "resources/click.ogg" }, -> { file("click.ogg") }]) { |given| Lota::Sound::Decoder.new(given) },
      "luax_getfile 1" => -> { Lota::Sound::Decoder.new(file("click.ogg"), 4096, :file) },
      "luax_getfiledata 1" => -> { Lota::Sound::Decoder.new("resources/click.ogg", 4096, :memory) },
      "luax_istype 1 Data" => -> { Lota::Sound::Decoder.new(sound_file, 4096) },
    },
    "love.sound.newSoundData" => {
      "lua_isnumber 1" => [-> { Lota::Sound::SoundData.new(8) }, -> { Lota::Sound::SoundData.new(8, 44_100, 16, 1) }],
      "luax_istype 1 Decoder" => -> { Lota::Sound::SoundData.new(Lota::Sound::Decoder.new(sound_file)) },
      "luax_cangetfile 1" => with([-> { "resources/click.ogg" }, -> { file("click.ogg") }]) { |given| Lota::Sound::SoundData.new(given) },
      "luax_getfile 1" => -> { Lota::Sound::SoundData.new("resources/click.ogg", 4096, :file) },
      "luax_getfiledata 1" => -> { Lota::Sound::SoundData.new("resources/click.ogg", 4096, :memory) },
      "luax_istype 1 Data" => -> { Lota::Sound::SoundData.new(sound_file) },
    },
    "love.thread.newThread" => {
      "lua_isstring 1" => [-> { Lota::Thread::Thread.new("nil\n") }, -> { Lota::Thread::Thread.new("resources/test.txt") }],
      "lua_gettop" => -> { Lota::Thread::Thread.new(bytes) },
      "luax_istype 1 File" => -> { Lota::Thread::Thread.new(file("test.txt")) },
      "luax_istype 1 FileData" => -> { Lota::Thread::Thread.new(archive) },
    },
    **TOUCHES.to_h do |love, name|
      ["love.touch.#{love}", { "lua_islightuserdata idx" => -> { with_finger { |id| Lota::Touch.public_send(name, id) } } }]
    end,
    "love.video.newVideoStream" => {
      "luax_getfile 1" => with([-> { "resources/sample.ogv" }, -> { file("sample.ogv") }]) { |given| Lota::Video::VideoStream.new(given) },
    },
    "love.window.setMode" => window { |setting| Lota::Window.set_mode(800, 600, **setting) },
    "love.window.updateMode" => {
      "lua_gettop" => -> { Lota::Window.update_mode(resizable: false) },
      "lua_isnumber 1" => -> { Lota::Window.update_mode(*Lota::Window.mode.first(2), resizable: false) },
      **window { |setting| Lota::Window.update_mode(**setting) },
    },
    "love.window.setVSync" => { "lua_type 1" => [-> { Lota::Window.vsync = false }, -> { Lota::Window.vsync = 0 }] },
    "love.window.showMessageBox" => {
      "lua_istable 3" => [
        -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", :info) } },
        -> { refused_dialog { Lota::Window.show_message_box("forms", "forms", ["OK"]) } },
      ],
      **fields({ enterbutton: 1, escapebutton: 1 }) do |field|
        refused_dialog { Lota::Window.show_message_box("forms", "forms", ["OK"], **field) }
      end,
    },
    "love.window.showFileDialog" => fields(DIALOG_SETTINGS) do |field|
      Lota::Window.show_file_dialog(:openfile, **REFUSED_FILTERS, **field) { nil }
    end,
    "RecordingDevice:start" => { "lua_gettop" => "needs a microphone; test/native/audio_source_test.rb checks its arguments" },
    "Source:setFilter" => {
      "lua_gettop" => [-> { source.set_filter(type: :lowpass, volume: 0.5) }, -> { source.set_filter }],
      "field type" => -> { source.set_filter(type: :lowpass) },
      "lua_type type" => -> { source.set_filter(type: "lowpass") },
      "lua_isnumber element" => -> { source.set_filter(type: :lowpass, highgain: 0.5) },
    },
    "Source:setEffect" => {
      "lua_gettop" => [-> { source.set_effect("cave") }, -> { source.set_effect("cave", type: :lowpass, volume: 0.5) }],
      "lua_isboolean 3" => [-> { source.set_effect("cave", true) }, -> { source.set_effect("cave", false) }],
      "field type" => -> { source.set_effect("cave", type: :lowpass) },
      "lua_type type" => -> { source.set_effect("cave", type: "lowpass") },
      "lua_isnumber element" => -> { source.set_effect("cave", type: :lowpass, highgain: 0.5) },
    },
    "Source:queue" => {
      "luax_istype 2 SoundData" => -> { queueable.queue(sound) },
      "lua_gettop" => [-> { queueable.queue(sound, 64) }, -> { queueable.queue(sound, 0, 64) }],
      "lua_islightuserdata 2" => -> { queueable.queue(sound.ffi_pointer, 0, 64, 44_100, 16, 1) },
    },
    "Data:performAtomic" => { "lua_gettop" => [-> { bytes.perform_atomic { nil } }, -> { bytes.perform_atomic(1) { |_one| nil } }] },
    "File:read" => { "lua_type 2" => [-> { file("test.txt").read(:data, 2) }, -> { file("test.txt").read(2) }] },
    "File:write" => {
      "lua_isstring 2" => -> { written { |to| to.write("love", 2) } },
      "luax_istype 2 Data" => -> { written { |to| to.write(bytes) } },
    },
    "Rasterizer:getGlyphData" => { "lua_type 2" => [-> { rasterizer.glyph_data("a") }, -> { rasterizer.glyph_data(97) }] },
    "Rasterizer:hasGlyphs" => {
      "lua_gettop" => -> { rasterizer.glyphs?("a", "b") },
      "lua_type i" => [-> { rasterizer.glyphs?("ab") }, -> { rasterizer.glyphs?(97) }],
    },
    "Buffer:setArrayData" => {
      "luax_istype 2 Data" => [-> { numbers.set_array_data(floats(4)) }, -> { numbers.set_array_data([[1], [2]], 2, 1, 1) }, -> { numbers.set_array_data([1, 2]) }],
      "lua_istable element" => [-> { numbers.set_array_data([[1], [2]]) }, -> { numbers.set_array_data([1, 2]) }],
    },
    "Font:getWidth" => { "lua_type 2" => [-> { font.width("a") }, -> { font.width(97) }] },
    "Font:getWrap" => {
      "luax_checkcoloredstring 2" => -> { font.wrap(7, 9) },
      "lua_istable idx" => [-> { font.wrap("a b", 9) }, -> { font.wrap([[1, 0, 0], "a b"], 9) }],
      "lua_istable element" => [-> { font.wrap(["a b"], 9) }, -> { font.wrap([[1, 0, 0], "a b"], 9) }],
    },
    "Font:hasGlyphs" => {
      "lua_gettop" => -> { font.glyphs?("a", "b") },
      "lua_type i" => [-> { font.glyphs?("ab") }, -> { font.glyphs?(97) }],
    },
    "Font:getKerning" => { "lua_type 2" => [-> { font.kerning("a", "v") }, -> { font.kerning(97, 118) }] },
    "Font:setFallbacks" => { "lua_gettop" => [-> { font.fallbacks = Graphics::Font.new(12) }, -> { font.fallbacks = [] }] },
    "Mesh:setVertices" => {
      "luax_istype 2 Data" => [-> { custom.set_vertices(floats(6)) }, -> { custom.set_vertices([[1, 2]], 2, 1) }],
    },
    "Mesh:setVertex" => { "lua_istable 3" => [-> { mesh.vertex = 1, [0, 0] }, -> { mesh.vertex = 1, 0, 0, 0, 0, 1, 1, 1, 1 }] },
    "Mesh:setAttributeEnabled" => {
      "lua_type 2" => [-> { mesh.attribute_enabled = "VertexColor", true }, -> { mesh.attribute_enabled = 0, true }],
    },
    "Mesh:isAttributeEnabled" => { "lua_type 2" => [-> { mesh.attribute_enabled?("VertexColor") }, -> { mesh.attribute_enabled?(0) }] },
    "Mesh:attachAttribute" => {
      "lua_type 2" => [-> { mesh.attach_attribute("VertexPosition", custom) }, -> { mesh.attach_attribute(0, custom) }],
      "luax_istype 3 Buffer" => -> { mesh.attach_attribute(0, vertices) },
    },
    "Mesh:setVertexMap" => {
      "luax_istype 2 Data" => -> { mesh.set_vertex_map(Lota::Data::ByteData.new("\0\0\1\0\2\0"), :uint16) },
      "lua_istable 2" => -> { mesh.set_vertex_map([1, 2, 3]) },
      "lua_gettop" => [-> { mesh.set_vertex_map(1, 2, 3) }, -> { mesh.set_vertex_map }],
    },
    "ParticleSystem:setSizes" => { "lua_gettop" => [-> { particles.sizes = 1 }, -> { particles.sizes = 1, 2 }] },
    "ParticleSystem:setColors" => {
      "lua_istable 2" => -> { particles.colors = [1, 1, 1, 1], [0, 0, 0] },
      "lua_gettop" => [-> { particles.colors = 1, 1, 1, 1 }, -> { particles.colors = [1, 1, 1, 1, 0, 0, 0, 1] }],
    },
    "ParticleSystem:setQuads" => {
      "lua_istable 2" => -> { particles.quads = [quad] },
      "lua_gettop" => [-> { particles.quads = quad, quad }, -> { particles.quads = [] }],
    },
    "Shader:send" => {
      "luax_istype 3 Data" => [-> { uniforms.__send__(:send, "spots", floats(4), 0, 16) }, -> { uniforms.__send__(:send, "turn", floats(16), :column) }],
      "luax_istype 4 Data" => -> { uniforms.__send__(:send, "turn", :column, floats(16)) },
      "lua_type startidx" => [-> { uniforms.__send__(:send, "turn", :column, identity) }, -> { uniforms.__send__(:send, "turn", identity) }],
      "lua_type startidx + 1" => [-> { uniforms.__send__(:send, "turn", :row, identity.each_slice(4).to_a) }, -> { uniforms.__send__(:send, "turn", identity.each_slice(4).to_a) }],
      "luax_istype startidx + i Transform" => -> { uniforms.__send__(:send, "turn", transform) },
      "lua_gettop" => SENT,
      "lua_istable element" => [-> { uniforms.__send__(:send, "turn", identity) }, -> { uniforms.__send__(:send, "turn", identity.each_slice(4).to_a) }],
    },
    "Shader:sendColor" => {
      "luax_istype 3 Data" => -> { uniforms.send_color("tint", floats(4)) },
      "lua_type startidx" => -> { uniforms.send_color("tint", [1, 1, 1, 1]) },
      "lua_type startidx + 1" => -> { uniforms.send_color("tint", [1, 1, 1, 1]) },
      "lua_gettop" => -> { uniforms.send_color("tint", [1, 1, 1, 1]) },
    },
    "SpriteBatch:add" => {
      "luax_istype startidx Quad" => PLACED.call(-> (*placement) { batch.add(quad, *placement) }),
      "luax_checkstandardtransform startidx" => PLACED.call(-> (*placement) { batch.add(*placement) }),
    },
    "SpriteBatch:set" => {
      "luax_istype startidx Quad" => PLACED.call(-> (*placement) { batch.set(1, quad, *placement) }),
      "luax_checkstandardtransform startidx" => PLACED.call(-> (*placement) { batch.set(1, *placement) }),
    },
    "SpriteBatch:addLayer" => {
      "luax_istype startidx Quad" => PLACED.call(-> (*placement) { layered.add_layer(1, quad, *placement) }),
      "luax_checkstandardtransform startidx" => PLACED.call(-> (*placement) { layered.add_layer(2, *placement) }),
    },
    "SpriteBatch:setLayer" => {
      "luax_istype startidx Quad" => PLACED.call(-> (*placement) { layered.layer = [1, 1, quad, *placement] }),
      "luax_checkstandardtransform startidx" => PLACED.call(-> (*placement) { layered.layer = [1, 2, *placement] }),
    },
    "SpriteBatch:setColor" => { "lua_istable 2" => [-> { batch.color = [1, 1, 1] }, -> { batch.color = 1, 1, 1, 1 }] },
    "SpriteBatch:attachAttribute" => {
      "luax_istype 3 Buffer" => [
        -> { four_sprites.attach_attribute("Tint", tints) },
        -> { four_sprites.attach_attribute("Tint", tinted) },
      ],
    },
    "TextBatch:set" => { "luax_checkcoloredstring 2" => [-> { text.set("a") }, -> { text.set([[1, 0, 0], "a"]) }] },
    "TextBatch:setf" => {
      "luax_checkcoloredstring 2" => [-> { text.setf("a", 9, :left) }, -> { text.setf([[1, 0, 0], "a"], 9, :center) }],
    },
    "TextBatch:add" => {
      "luax_checkcoloredstring 2" => [-> { text.add("a") }, -> { text.add([[1, 0, 0], "a"]) }],
      "luax_istype 3 Transform" => PLACED.call(-> (*placement) { text.add("a", *placement) }),
    },
    "TextBatch:addf" => {
      "luax_checkcoloredstring 2" => [-> { text.addf("a", 9, :left) }, -> { text.addf([[1, 0, 0], "a"], 9, :left) }],
      "luax_istype 5 Transform" => PLACED.call(-> (*placement) { text.addf("a", 9, :left, *placement) }),
    },
    "Texture:replacePixels" => {
      "luax_istype 2 CompressedImageData" => [
        -> { Graphics::Image.new("resources/love.dxt1").replace_pixels(Lota::Image::CompressedData.new("resources/love.dxt1"), 1, 1, 0, 0, nil, 1) },
        -> { image.replace_pixels(image_data, 1, 1, 0, 0) },
      ],
    },
    "Texture:renderTo" => {
      "lua_gettop" => [-> { canvas.render_to { nil } }, -> { Graphics::Canvas.new(4, 4, 2).render_to(2) { nil } }],
    },
    "ImageData:setPixel" => {
      "lua_istable 4" => [-> { image_data.pixel = 0, 0, [1, 1, 1, 1] }, -> { image_data.pixel = 0, 0, 1, 1, 1, 1 }],
    },
    "Transform:setMatrix" => {
      "lua_type idx" => [-> { transform.matrix = [:column, *identity] }, -> { transform.matrix = identity }],
      "luax_checkmatrix idx" => -> { transform.matrix = identity },
      "lua_istable idx" => [-> { transform.matrix = [identity] }, -> { transform.matrix = [:row, identity.each_slice(4).to_a] }],
      "lua_istable element" => [-> { transform.matrix = identity }, -> { transform.matrix = identity.each_slice(4).to_a }],
    },
    **{ "Body:applyForce" => :apply_force, "Body:applyLinearImpulse" => :apply_linear_impulse }.transform_values do |name|
      {
        "lua_gettop" => [-> { body.public_send(name, 1, 1) }, -> { body.public_send(name, 1, 1, 0, 0) }, -> { body.public_send(name, 1, 1, 0, 0, true) }],
        "lua_type 4" => -> { body.public_send(name, 1, 1, true) },
      }
    end,
    "SoundData:setSample" => { "lua_gettop" => [-> { sound.sample = 0, 0.5 }, -> { sound.sample = 0, 1, 0.5 }] },
    "SoundData:getSample" => { "lua_gettop" => [-> { sound.sample(0) }, -> { sound.sample(0, 1) }] },
    "Channel:push" => { "luax_checkvariant 2" => -> { channel.push([1, "a", true, bytes]) } },
    "Channel:supply" => {
      "luax_checkvariant 2" => -> { channel.supply([bytes], 0) },
      "lua_isnumber 3" => -> { channel.supply(1, 0) },
    },
    "Channel:demand" => { "lua_isnumber 2" => [-> { channel.demand(0) }, -> { channel.push(1) && channel.demand }] },
    "Channel:performAtomic" => { "lua_gettop" => [-> { channel.perform_atomic { nil } }, -> { channel.perform_atomic(1) { nil } }] },
    "LuaThread:start" => {
      "lua_gettop" => -> { Lota::Thread::Thread.new("nil\n").tap(&:start).wait },
      "luax_checkvariant i+2" => -> { Lota::Thread::Thread.new("nil\n").tap { |thread| thread.start(1, bytes) }.wait },
    },
    "VideoStream:setSync" => {
      "luax_istype 2 Source" => -> { stream.sync = source },
      "luax_istype 2 VideoStream" => [-> { stream.sync = Lota::Video::VideoStream.new("resources/sample.ogv") }, -> { stream.sync = nil }],
    },
    **BUTTONS.to_h do |love, buttons|
      ["Joystick:#{love}", pressed(*buttons)]
    end,
    "love.graphics.newComputeShader" => {
      **sources { |*given| where_supported { Graphics::ComputeShader.new(computed(given.last)) } },
      **options { |option| where_supported { Graphics::ComputeShader.new(COMPUTE, **option) } },
    },
  }.freeze
  private_constant :TYPED

  require_relative "forms_given"
  require_relative "forms_elsewhere"
  require_relative "forms_defaulted"
  require_relative "forms_shared"

  CALLS = TYPED.merge(GIVEN, ELSEWHERE, DEFAULTED, SHARED) { |_name, one, other| one.merge(other) { |_test, calls, more| [*calls, *more] } }
    .transform_values { |forms| forms.transform_values { |calls| calls.is_a?(String) ? calls : Array(calls) } }.freeze
end
