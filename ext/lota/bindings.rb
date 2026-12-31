# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The LÖVE functions Lota::Native binds (tasks/bindings/binding_list.rb).
#
# `generate` lists a function the binding generator writes from its wrap
# function, into ext/lota/native/generated and
# sig/_internal/lota/native/generated.rbs (`rake bindings:generate`). A form it
# limits, by how many arguments it binds or by a condition that picks the
# form, says why. `list` is the position of a list that LÖVE reads from a
# table or from every argument, and Ruby passes as one Array. `generate_forms`
# lists a function whose forms the generator binds apart, each under a name of
# its own that Ruby calls, since LÖVE chooses among them by a value's type or by
# how many arguments there are. `always` has the conditions that Ruby decides
# one way in every form, each with why. `bound_by_hand` lists a function bound in
# ext/lota/native/*.cpp instead, with the reason the generator cannot
# write it. `bound_from_lua` lists a function whose C++ LÖVE replaces with
# Lua of its own, in a wrap_*.lua file, which Lota ports by hand, as a game
# runs the Lua (doc/contributors/design/translation.md); the generator knows
# which those are (tasks/bindings/lua_functions.rb), refuses to port their C++,
# and says where the Lua is and when it runs. LÖVE's boot-time functions in
# src/modules/love/love.cpp (_setGammaCorrect, _setRenderers,
# _setHighDPIAllowed, and the like) are not wrap functions, so they are bound by
# hand and not listed here.

# `ground` says why a function is bound by hand. It's `:ruby` where Ruby has to
# do something else than Lua does, as where it holds a Ruby value. It's `:cost`
# where teaching the generator to read the function would take more code than
# the binding does, which counts as none for a function whose Ruby method calls
# another's binding. The reason says what the function does that has this effect.

# A form of a function that Lota doesn't have is in its entry's `left_out`,
# under the test in LÖVE that chooses it, with why Ruby can't express it.

# Why a function doesn't take the table LÖVE fills in and returns.
filled = "the table a game gives LÖVE to fill in; Lota returns a frozen record, which nothing can fill in (rule 29 " \
  "of doc/contributors/design/translation.md)"

# love.audio
generate "love.audio.getActiveSourceCount"
bound_by_hand "love.audio.newSource", ground: :cost,
  reason: "converts a filename, a File, or Data into a Decoder, and a Decoder into SoundData, through " \
    "love.sound's wrap " \
    "functions (luax_convobj); Lota::Audio::Source.new calls Lota::Sound's, and Lota binds the source type " \
    "check and the forms with a SoundData and a Decoder"
generate_forms "love.audio.play", {
  "play" => { "lua_istable(L, 1)" => false, "lua_gettop(L) > 1" => false },
  "play_sources" => { "lua_istable(L, 1)" => true, "lua_gettop(L) > 1" => true },
}
generate_forms "love.audio.stop", {
  "stop" => { "lua_isnone(L, 1)" => true, "lua_istable(L, 1)" => false, "lua_gettop(L) > 1" => false },
  "stop_source" => { "lua_isnone(L, 1)" => false, "lua_istable(L, 1)" => false, "lua_gettop(L) > 1" => false },
  "stop_sources" => { "lua_isnone(L, 1)" => false, "lua_istable(L, 1)" => true, "lua_gettop(L) > 1" => true },
}
generate "love.audio.setVolume"
generate "love.audio.getVolume"
generate "Source:play"
generate "Source:stop"
generate "Source:pause"
generate "Source:setPitch"
generate "Source:getPitch"
generate "Source:setVolume"
generate "Source:getVolume"
generate "Source:setLooping"
generate "Source:isLooping"
generate "Source:isPlaying"
generate "Source:getChannelCount"
generate "Source:getType"
generate "Source:clone"
generate "Source:seek"
generate "Source:tell"
generate "Source:getDuration"
bound_by_hand "love.audio.setOrientation", ground: :cost,
  reason: "reads six numbers into a C array, whose indices past four clang-tidy's readability-magic-numbers " \
    "refuses; Lota binds them as an Array"
bound_by_hand "love.audio.getOrientation", ground: :cost,
  reason: "pushes six numbers from a C array, as love.audio.setOrientation reads them"
bound_by_hand "love.audio.getDistanceModel", ground: :cost,
  reason: "returns no value where the model has no name, which no model LÖVE sets lacks; Lota binds the name"
generate "Source:setPosition"
generate "Source:getPosition"
generate "Source:setVelocity"
generate "Source:getVelocity"
generate "Source:setDirection"
generate "Source:getDirection"
generate "Source:setCone"
generate "Source:getCone"
generate "Source:setRelative"
generate "Source:isRelative"
generate "Source:setVolumeLimits"
generate "Source:getVolumeLimits"
generate "Source:setAttenuationDistances"
generate "Source:getAttenuationDistances"
generate "Source:setRolloff"
generate "Source:getRolloff"
generate "Source:setAirAbsorption"
generate "Source:getAirAbsorption"
generate "Source:getFreeBufferCount"
generate "love.audio.setPosition"
generate "love.audio.getPosition"
generate "love.audio.setVelocity"
generate "love.audio.getVelocity"
generate "love.audio.setDopplerScale"
generate "love.audio.getDopplerScale"
generate "love.audio.setDistanceModel"
generate "love.audio.newQueueableSource"
generate "love.audio.getMaxSceneEffects"
generate "love.audio.getMaxSourceEffects"
generate "love.audio.isEffectsSupported"
generate "love.audio.setMixWithSystem"
generate "love.audio.getPlaybackDevice"
generate "love.audio.setPlaybackDevice"
generate "love.audio.setOutputSpatialization"
generate "love.audio.getOutputSpatialization"
generate "love.audio.getOutputSpatializationFilters"
generate "love.audio.getPlaybackDevices"
bound_by_hand "love.audio.getRecordingDevices", ground: :ruby,
  reason: "Ruby gets the devices without the nameless " \
    "device LÖVE lists when nothing can record, which cannot start (doc/contributors/upstream/009.md)"
generate "love.audio.getActiveEffects"
generate_forms "love.audio.pause", {
  "pause" => { "lua_isnone(L, 1)" => true, "lua_istable(L, 1)" => false, "lua_gettop(L) > 1" => false },
  "pause_source" => { "lua_isnone(L, 1)" => false, "lua_istable(L, 1)" => false, "lua_gettop(L) > 1" => false },
  "pause_sources" => { "lua_isnone(L, 1)" => false, "lua_istable(L, 1)" => true, "lua_gettop(L) > 1" => true },
}
bound_by_hand "love.audio.setEffect", ground: :cost,
  reason: "reads its settings from a table with lua_next, each by the type its parameter has, which the " \
    "generator does not port; Lota reads them as the pairs Lota::Audio.set_effect makes of its keywords"
bound_by_hand "love.audio.getEffect", ground: :cost,
  reason: "pushes each setting as the type its parameter has, in a switch that no other function has; Lota " \
    "returns the settings as pairs, which Lota::Audio.effect makes a frozen record",
  left_out: { "lua_istable 2" => filled }
bound_by_hand "Source:setFilter", ground: :cost,
  reason: "reads its settings through setFilterReadFilter, a helper the parser does not follow, as " \
    "love.audio.setEffect reads its own"
bound_by_hand "Source:getFilter", ground: :cost,
  reason: "pushes each setting as the type its parameter has, in getFilterWriteFilter's switch, which " \
    "Source:getEffect shares, as Lota's filter_pairs is shared",
  left_out: { "lua_istable idx" => filled }
bound_by_hand "Source:setEffect", ground: :cost,
  reason: "reads a boolean or a filter's settings, by its Lua type, through setFilterReadFilter"
bound_by_hand "Source:getEffect", ground: :cost,
  reason: "returns the filter's settings through getFilterWriteFilter after whether the effect is set",
  left_out: { "lua_istable idx" => filled }
generate "Source:getActiveEffects"
bound_by_hand "Source:queue", ground: :ruby,
  reason: "reads a SoundData or a light userdata, and its offset and length by how many arguments it is " \
    "given (lua_gettop); Lota binds each form, and Lota::Audio::Source#queue counts the arguments and takes a " \
    "Fiddle::Pointer for the light userdata"
generate "RecordingDevice:start"
generate "RecordingDevice:stop"
generate "RecordingDevice:getData"
generate "RecordingDevice:getSampleCount"
generate "RecordingDevice:getSampleRate"
generate "RecordingDevice:getBitDepth"
generate "RecordingDevice:getChannelCount"
generate "RecordingDevice:getName"
generate "RecordingDevice:isRecording"

# love.data
generate "love.data.newDataView"
bound_by_hand "love.data.newByteData", ground: :cost,
  reason: "copies a string with its length, or a Data from a pointer it computes with C-style casts, which " \
    "clang-tidy refuses; Lota binds the forms with a Data, a string, and a size, and copies a Data " \
    "through a std::span"
bound_by_hand "love.data.compress", ground: :cost,
  reason: "takes bytes from a string with its length or from any Data, and gives them as a string or a Data; " \
    "the functions of love.data that do share Lota's reading and giving of them (bytes_of, string_of), " \
    "which generated bindings would write out for each kind of source and container"
bound_by_hand "love.data.decompress", ground: :cost,
  reason: "takes bytes from a string with its length or from any Data, and gives them as a string or a Data, as " \
    "love.data.compress, or takes a CompressedData alone, which Lota binds as a form of its own"
bound_by_hand "love.data.encode", ground: :cost,
  reason: "takes bytes from a string with its length or from any Data, and gives them as a string or a Data, as " \
    "love.data.compress"
bound_by_hand "love.data.decode", ground: :cost,
  reason: "takes bytes from a string with its length or from any Data, and gives them as a string or a Data, as " \
    "love.data.compress"
bound_by_hand "love.data.hash", ground: :cost,
  reason: "takes bytes from a string with its length or from any Data, and gives them as a string or a Data, as " \
    "love.data.compress, after a container type that the variant it marks deprecated leaves out; Lota " \
    "marks the variant in Ruby and binds the hash of either"
bound_by_hand "love.data.pack", ground: :ruby,
  reason: "packs its values through lua53_str_pack, Lua 5.3's string.pack, which reads them from the lua_State " \
    "and which Lota does not build (doc/contributors/design/engine.md); Lota::Data.pack ports it to Ruby and writes the bytes " \
    "through the engine"
bound_by_hand "love.data.unpack", ground: :ruby,
  reason: "unpacks through lua53_str_unpack, as love.data.pack packs; Lota::Data.unpack ports it to Ruby over " \
    "the Data's bytes"
bound_by_hand "love.data.getPackedSize", ground: :ruby,
  reason: "is lua53_str_packsize, Lua 5.3's string.packsize, outside the wrap files; Lota::Data.packed_size " \
    "ports it to Ruby"
generate "ByteData:clone"
bound_by_hand "ByteData:setString", ground: :cost,
  reason: "reads its string's length into size with luaL_checklstring, which the port does not write, and " \
    "copies with memcpy to a pointer it computes with C-style casts, which clang-tidy refuses; Lota copies " \
    "through a std::span"
bound_by_hand "ByteData:setFloat", ground: :cost,
  reason: "returns w_ByteData_setT<float>, a template that writes through a pointer it casts the Data's bytes " \
    "to, which clang-tidy refuses; Lota's template, which its eight functions share, copies through a " \
    "std::span"
bound_by_hand "ByteData:setDouble", ground: :cost,
  reason: "returns w_ByteData_setT<double>, as ByteData:setFloat"
bound_by_hand "ByteData:setInt8", ground: :cost,
  reason: "returns w_ByteData_setT<int8>, as ByteData:setFloat"
bound_by_hand "ByteData:setUInt8", ground: :cost,
  reason: "returns w_ByteData_setT<uint8>, as ByteData:setFloat"
bound_by_hand "ByteData:setInt16", ground: :cost,
  reason: "returns w_ByteData_setT<int16>, as ByteData:setFloat"
bound_by_hand "ByteData:setUInt16", ground: :cost,
  reason: "returns w_ByteData_setT<uint16>, as ByteData:setFloat"
bound_by_hand "ByteData:setInt32", ground: :cost,
  reason: "returns w_ByteData_setT<int32>, as ByteData:setFloat"
bound_by_hand "ByteData:setUInt32", ground: :cost,
  reason: "returns w_ByteData_setT<uint32>, as ByteData:setFloat"
generate "CompressedData:clone"
generate "CompressedData:getFormat"
generate "DataView:clone"

# love.event
generate "love.event.pump"
generate "love.event.clear"
bound_by_hand "love.event.poll_i", ground: :ruby,
  reason: "returns a message's name and a computed number of arguments (luax_pushmessage), as love.event.wait; " \
    "wrap_Event.lua's love.event.poll returns it as a Lua iterator, which Lota::Event.poll ports as an " \
    "Enumerator over its binding (rule 15), so a game reaches it only through poll and it has no Lota name of " \
    "its own"
bound_by_hand "love.event.push", ground: :ruby,
  reason: "reads a Variant of any kind at every position after the name (luax_checkvariant), as many as it is " \
    "given; Lota binds each as the tokens Lota::Variant makes of it"
bound_by_hand "love.event.quit", ground: :ruby,
  reason: "reads a Variant of any kind at every position (luax_checkvariant), as many as it is given, and one nil " \
    "when it is given none; Lota binds each as love.event.push's"
bound_by_hand "love.event.wait", ground: :ruby,
  reason: "returns a message's name and a computed number of arguments (luax_pushmessage), which the generator " \
    "does not port; Lota returns them as the Array Lota::Event.poll yields, as it does for the message w_poll_i " \
    "pushes"
bound_by_hand "love.event.restart", ground: :ruby,
  reason: "reads a Variant of any kind at every position, nil included (luax_checkvariant), into the message that " \
    "love.event.quit queues; Lota::Event.restart calls quit with \"restart\" first"
bound_by_hand "love.event.setModalDrawCallback", ground: :ruby,
  reason: "keeps a Lua function in a Reference and calls it with lua_cpcall (drawCallback), which the " \
    "generator does not port; Lota keeps a Ruby callable as a root of the garbage collector"
bound_by_hand "love.event._setDefaultModalDrawCallback", ground: :ruby,
  reason: "keeps a Lua function in a Reference, as love.event.setModalDrawCallback does; only Lota::Boot " \
    "calls it, with each new frame of its loop, as only boot.lua calls LÖVE's"

# love.filesystem
generate "love.filesystem.init"
generate "love.filesystem.setSource"
generate "FileData:clone"
bound_by_hand "love.filesystem.newFileData", ground: :cost,
  reason: "converts its argument through luax_getfiledata, which returns nil and a message for a file it cannot " \
    "read and returns its count of values as a variable (nresults); Lota ports Filesystem::newFileData so it " \
    "need not open PhysicsFS, and reads a file or a File in Ruby"
bound_by_hand "love.filesystem.newFile", ground: :cost,
  reason: "LÖVE deprecated it for openFile, which it repeats with a mode that may be left out; Lota::Filesystem." \
    "new_file marks it deprecated and calls openFile's binding"

generate "love.filesystem.setFused"
generate "love.filesystem.isFused"
generate "love.filesystem._setAndroidSaveExternal"
generate "love.filesystem.setIdentity"
generate "love.filesystem.getIdentity"
generate "love.filesystem.getSaveDirectory"
generate "love.filesystem.createDirectory"
generate "love.filesystem.remove"
bound_by_hand "love.filesystem.getInfo", ground: :cost,
  reason: "reads its file type at a position it computes (startidx), returns nil or a table, and sets two of " \
    "the table's fields only where the file has them; no other function sets a field on a condition. Lota " \
    "returns the fields, which Lota::Filesystem.info makes a frozen Data",
  left_out: { "lua_istable startidx" => filled }
bound_by_hand "love.filesystem.read", ground: :cost,
  reason: "pushes the bytes it read as a string with their length (lua_pushlstring), or as the FileData, which " \
    "it then releases; Lota::Filesystem.read chooses its container as it does, and binds both"
bound_by_hand "love.filesystem.load", ground: :ruby,
  reason: "compiles the file it reads as a Lua chunk (luaL_loadbufferx), which calls back into Lua; Lota " \
    "binds its mode check and its read, and Lota::Filesystem.load compiles the source as Ruby, or loads it as a " \
    "compiled instruction sequence when it is binary",
  unraised: {
    "only \"bt\" is supported on this Lua interpreter\n" => "raised only by a LÖVE built with a Lua older than 5.2 " \
      "that is not LuaJIT (wrap_Filesystem.cpp:772-787); Ruby loads source and binary alike, so Lota takes every mode",
    "Memory allocation error: %s\n" => "raised when Lua's compiler runs out of memory (LUA_ERRMEM, " \
      "wrap_Filesystem.cpp:794-795); Ruby's compiler raises its own NoMemoryError then",
  }
bound_by_hand "love.filesystem.write", ground: :ruby,
  reason: "returns w_write_or_append, which reads a string or any Data by its kind (luax_istype); Lota " \
    "binds the two forms as two functions, which write no more than the string or Data holds where LÖVE " \
    "reads past its end for a larger size, since Ruby gives no memory past a String or a Data"
bound_by_hand "love.filesystem.lines", ground: :ruby,
  reason: "returns an iterator, a C closure over the open File (w_File_lines_i), which the generator does " \
    "not port; Lota binds the iterator as a class whose next_line Lota::Filesystem.lines enumerates"
generate "love.filesystem.getSource"
generate "love.filesystem.mountFullPath"
generate "love.filesystem.mountCommonPath"
generate "love.filesystem.unmountFullPath"
generate "love.filesystem.unmountCommonPath"
generate "love.filesystem.getFullCommonPath"
generate "love.filesystem.getWorkingDirectory"
generate "love.filesystem.getUserDirectory"
generate "love.filesystem.getAppdataDirectory"
generate "love.filesystem.getSourceBaseDirectory"
generate "love.filesystem.getRealDirectory"
generate "love.filesystem.canonicalizeRealPath"
generate "love.filesystem.getExecutablePath"
generate "love.filesystem.exists"
generate "love.filesystem.setSymlinksEnabled"
generate "love.filesystem.areSymlinksEnabled"
bound_by_hand "love.filesystem.getRequirePath", ground: :cost,
  reason: "joins the path's elements with semicolons in a loop, which the generator does not port"
bound_by_hand "love.filesystem.setRequirePath", ground: :cost,
  reason: "splits its argument at semicolons in a loop (std::getline), which the generator does not port"
bound_by_hand "love.filesystem.getCRequirePath", ground: :cost,
  reason: "joins the path's elements in a loop, as love.filesystem.getRequirePath"
bound_by_hand "love.filesystem.setCRequirePath", ground: :cost,
  reason: "splits its argument in a loop, as love.filesystem.setRequirePath"
generate "love.filesystem.getDirectoryItems"
generate_forms "love.filesystem.mount", {
  "mount_data" => {
    "luax_istype(L, 1, Data::type)" => true, "luax_istype(L, 1, FileData::type) && !lua_isstring(L, 3)" => false
  },
  "mount_archive" => { "luax_istype(L, 1, Data::type)" => false, "luax_istype(L, 1, NativeFile::type)" => false },
}, always: {
  "luax_istype(L, 1, FileData::type) && !lua_isstring(L, 3)" => "Lota::Filesystem.mount passes a FileData's name " \
    "with it, as LÖVE's form for one reads it",
  "luax_istype(L, 1, NativeFile::type)" => "LÖVE pushes every NativeFile as a File, and so never takes its form for " \
    "one (doc/contributors/upstream/031.md); Lota::Filesystem.mount passes its name, as that form means to",
}
generate_forms "love.filesystem.unmount", {
  "unmount_data" => { "luax_istype(L, 1, Data::type)" => true },
  "unmount_archive" => { "luax_istype(L, 1, Data::type)" => false },
}
bound_by_hand "love.filesystem.append", ground: :ruby,
  reason: "returns w_write_or_append, as love.filesystem.write; Lota binds the two forms as two functions, " \
    "which append no more than the string or Data holds, as love.filesystem.write writes no more"

# love.font
bound_by_hand "love.font.newRasterizer", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds (lua_type), calling w_newTrueTypeRasterizer or " \
    "w_newBMFontRasterizer for two of them; Lota::Font::Rasterizer.new chooses as it does, and binds all " \
    "three forms"
bound_by_hand "love.font.newTrueTypeRasterizer", ground: :cost,
  reason: "chooses between the default font and a font in data by its first argument's kind, and reads its " \
    "settings as a string or a table at a position that depends on that (luax_checktruetypesettings); Lota " \
    "binds both forms, with the settings' hinting, DPI scale, and sdf"
bound_by_hand "love.font.newBMFontRasterizer", ground: :cost,
  reason: "reads its images from a table in a loop, converting each through convimagedata, which passes the " \
    "lua_State to love.image.newImageData (luax_convobj); Lota::Font::BMFontRasterizer.new converts each " \
    "image to an ImageData, and Lota binds them as an Array"
bound_by_hand "love.font.newImageRasterizer", ground: :cost,
  reason: "converts its image through convimagedata, as love.font.newBMFontRasterizer; " \
    "Lota::Font::ImageRasterizer.new converts it to an ImageData, which Lota binds with the glyphs, extra " \
    "spacing, and DPI scale"
generate_forms "love.font.newGlyphData", {
  "new_glyph_data_of_text" => { "lua_type(L, 2) == LUA_TSTRING" => true },
  "new_glyph_data" => { "lua_type(L, 2) == LUA_TSTRING" => false },
}
generate "Rasterizer:getHeight"
generate "Rasterizer:getAdvance"
generate "Rasterizer:getAscent"
generate "Rasterizer:getDescent"
generate "Rasterizer:getLineHeight"
generate_forms "Rasterizer:getGlyphData", {
  "glyph_data_of_text" => { "lua_type(L, 2) == LUA_TSTRING" => true },
  "glyph_data" => { "lua_type(L, 2) == LUA_TSTRING" => false },
}
generate "Rasterizer:getGlyphCount"
bound_by_hand "Rasterizer:hasGlyphs", ground: :cost,
  reason: "reads every argument in a loop, each as a string or a number by its kind; Lota binds both forms, " \
    "which Lota::Font::Rasterizer#glyphs? asks of each argument"
generate "GlyphData:clone"
generate "GlyphData:getWidth"
generate "GlyphData:getHeight"
generate "GlyphData:getDimensions"
generate "GlyphData:getGlyph"
generate "GlyphData:getGlyphString"
generate "GlyphData:getAdvance"
generate "GlyphData:getBearing"
generate "GlyphData:getBoundingBox"
generate "GlyphData:getFormat"

# love.graphics
generate "love.graphics.isActive"
generate "love.graphics.isCreated"
generate "love.graphics.reset"
generate "love.graphics.origin"
bound_by_hand "love.graphics.push", ground: :cost,
  reason: "tests its stack type's const char * as a bool (if (sname && ...)), which clang-tidy's " \
    "readability-implicit-bool-conversion refuses; Lota binds it with a stack type and a Transform, either " \
    "of which may be nil"
generate "love.graphics.pop"
generate "love.graphics.translate"
generate "love.graphics.scale"
generate "love.graphics.shear"
generate "love.graphics.getBackgroundColor"
generate "love.graphics.getWidth"
generate "love.graphics.getHeight"
generate "love.graphics.getDimensions"
generate "love.graphics.getColor"
generate "love.graphics.setLineWidth"
generate "love.graphics.getLineWidth"
generate "love.graphics.setLineStyle"
generate "love.graphics.getLineStyle"
generate "love.graphics.rectangle"
generate "love.graphics.ellipse"
generate "love.graphics.circle"
generate "Texture:isCanvas"
generate "Texture:getTextureType"
generate "Texture:getLayerCount"
generate "Texture:getMipmapCount"
generate "Texture:getDPIScale"
generate "Texture:isFormatLinear"
generate "Texture:isCompressed"
generate "Texture:getMSAA"
generate "Texture:setFilter"
generate "Texture:getFilter"
generate "Texture:setMipmapFilter"
generate "Texture:getMipmapFilter"
generate "Texture:setWrap"
generate "Texture:getWrap"
generate "Texture:getFormat"
generate "Texture:isComputeWritable"
generate "Texture:isReadable"
generate "Texture:getMipmapMode"
generate "Texture:getDepthSampleMode"
generate "Texture:setDepthSampleMode"
generate "Texture:generateMipmaps"
generate "Texture:getDebugName"
bound_by_hand "Texture:renderTo", ground: :ruby,
  reason: "calls a Lua function with lua_pcall between setting the texture as the render target and putting " \
    "back the targets set before, which the generator does not port; Lota binds the slice and the block, " \
    "which it calls with no arguments, where LÖVE passes the function the arguments that follow it"
generate "love.graphics.setFont"
generate "love.graphics.setDefaultFilter"
generate "SpriteBatch:clear"
generate "SpriteBatch:flush"
generate "SpriteBatch:setTexture"
generate "SpriteBatch:setColor", assume: { "lua_istable(L, 2)" => false }, reason: "Ruby passes an Array's numbers apart"
generate "SpriteBatch:getColor"
generate "SpriteBatch:getCount"
generate "SpriteBatch:getBufferSize"
generate "SpriteBatch:setDrawRange"
generate "Quad:setViewport"
generate "Quad:getViewport"
generate "Quad:getTextureDimensions"
generate "Quad:setLayer"
generate "Quad:getLayer"
bound_by_hand "love.graphics.newQuad", ground: :cost,
  reason: "fills in a Viewport's fields one by one, and Viewport has no constructor that takes them, so that " \
    "clang-tidy's bugprone-easily-swappable-parameters refuses the four numbers; Lota::Graphics::Quad.new " \
    "chooses the form as LÖVE does, and binds those with a texture and with numbers"
generate "love.graphics.newSpriteBatch"
bound_by_hand "SpriteBatch:add", ground: :cost,
  reason: "asks for a Quad where the form without one has its placement, as love.graphics.drawLayer, in a " \
    "helper that SpriteBatch:set shares and that returns early; Lota binds the Quad or nil and the nine " \
    "numbers as an Array or a Transform"
bound_by_hand "SpriteBatch:set", ground: :cost,
  reason: "reads its Quad and placement as SpriteBatch:add does"
generate "SpriteBatch:getTexture"
generate "SpriteBatch:getDrawRange"
generate "Texture:getWidth"
generate "Texture:getHeight"
generate "Texture:getDimensions"
generate "Texture:getDepth"
generate "Texture:getPixelWidth"
generate "Texture:getPixelHeight"
generate "Texture:getPixelDimensions"
bound_by_hand "Texture:replacePixels", ground: :cost,
  reason: "reads an ImageData or a CompressedImageData by its type (luax_istype), and its slice only for a " \
    "texture that is not 2D; Lota binds the ImageData or CompressedImageData, and the arguments after it as an Array"
generate "love.graphics.setColor", assume: { "lua_istable(L, 1)" => false }, reason: "Ruby passes an Array's numbers apart"
bound_by_hand "love.graphics.present", ground: :ruby,
  reason: "passes LÖVE's lua_State to Graphics::present for its screenshot callbacks, which Lota replaces " \
    "with deliver_screenshot"
bound_by_hand "love.graphics.newCanvas", ground: :cost,
  reason: "reads its settings table through luax_checktexturesettings, at a position it computes; " \
    "Lota::Graphics::TextureSettings reads the keywords into a bound Texture::Settings, and Lota binds the rest"
bound_by_hand "love.graphics.newImage", ground: :cost,
  reason: "LÖVE 12 makes it with w_newTexture (wrap_Graphics.cpp:1272-1276); Lota::Graphics::Image.new calls " \
    "Lota::Graphics::Texture.new, bound with newTexture"
bound_by_hand "love.graphics.newTexture", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds, and reads its images through getImageData and " \
    "luax_getdata, which the generator does not port; Lota binds every form, its settings as newCanvas's"
bound_by_hand "love.graphics.newArrayImage", ground: :cost,
  reason: "calls w_newArrayTexture (wrap_Graphics.cpp:1278-1294); Lota::Graphics::ArrayImage.new calls " \
    "Lota::Graphics::ArrayTexture.new, bound with love.graphics.newArrayTexture"
bound_by_hand "love.graphics.newCubeImage", ground: :cost,
  reason: "calls w_newCubeTexture (wrap_Graphics.cpp:1278-1294); Lota::Graphics::CubeImage.new calls " \
    "Lota::Graphics::CubeTexture.new, bound with love.graphics.newCubeTexture"
bound_by_hand "love.graphics.newVolumeImage", ground: :cost,
  reason: "calls w_newVolumeTexture (wrap_Graphics.cpp:1278-1294); Lota::Graphics::VolumeImage.new calls " \
    "Lota::Graphics::VolumeTexture.new, bound with love.graphics.newVolumeTexture"
bound_by_hand "love.graphics.setCanvas", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds and count, and reads a table of targets and options; " \
    "Lota binds its arguments as an Array, and the table of targets with its options as keywords"
bound_by_hand "love.graphics.clear", ground: :cost,
  reason: "reads its stencil and depth at a position it computes (startidx)"
bound_by_hand "love.graphics.readbackTexture", ground: :cost,
  reason: "reads its slice only for a texture that is not 2D, so an argument before the optional ones may be " \
    "nil, and sets its rectangle's fields one by one, which clang-tidy's " \
    "bugprone-easily-swappable-parameters refuses in the parameters they come from; Lota binds the " \
    "arguments after the texture as an Array, which love.graphics.readbackTextureAsync reads the same way"
bound_by_hand "love.graphics.newFont", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds, and makes its Rasterizer through love.font's " \
    "wrap functions (w_newRasterizer, w_newTrueTypeRasterizer), which read a settings table; Lota binds the " \
    "default font at a size, a TrueType font in any Data at a size, a font from FileData alone, a BMFont, " \
    "and a font from a Rasterizer, and Lota::Graphics::Font.new reads a file name or a File into FileData " \
    "as luax_getfiledata does"
generate "love.graphics.getFont"
generate "love.graphics.getDefaultFilter"
bound_by_hand "love.graphics.print", ground: :cost,
  reason: "reads its text through luax_checkcoloredstring, which the generator could read as an Array, but " \
    "clang-tidy's bugprone-easily-swappable-parameters refuses an Array beside the Object of a placement, " \
    "and a type that tells them apart, with the teaching, takes as much code as the bindings of the three " \
    "functions it would write; Lota binds the form with the nine numbers and the form with a Transform, " \
    "each with a Font or nil"
bound_by_hand "love.graphics.printf", ground: :cost,
  reason: "reads its wrap limit and alignment between the numbers of its placement, so that LÖVE has no one " \
    "call that reads a placement for the generator to find; Lota binds the forms with the numbers and " \
    "with a Transform"
bound_by_hand "love.graphics.draw", ground: :cost,
  reason: "asks for a Quad where the form without one has its placement, as love.graphics.drawLayer, and draws " \
    "any Drawable, a class that Lota::Native doesn't have; Lota binds each class that LÖVE draws, and a " \
    "Texture through a Quad, each with its nine numbers as an Array or with a Transform"
bound_by_hand "love.graphics.drawLayer", ground: :cost,
  reason: "asks for a Quad where the form without one has its placement, so that one argument is read as both; " \
    "Lota binds the Quad or nil, and the nine numbers as an Array or a Transform"
bound_by_hand "love.graphics.line", ground: :cost,
  reason: "reads its coordinates in a loop over every argument, or from a table; Lota::Graphics.line passes " \
    "them as one Array"
bound_by_hand "love.graphics.arc", ground: :cost,
  reason: "takes a fifth more time as a generated binding, whose seven or eight parameters Rice reads one by one; " \
    "Lota binds what follows the arc mode as an Array"
generate "love.graphics.setBlendMode"
generate "love.graphics.getBlendMode"
generate "love.graphics.setColorMask"
generate "love.graphics.getColorMask"
generate "love.graphics.setDepthMode"
generate "love.graphics.getDepthMode"
generate "love.graphics.setFrontFaceWinding"
generate "love.graphics.getFrontFaceWinding"
generate "love.graphics.setLineJoin"
generate "love.graphics.getLineJoin"
generate "love.graphics.setMeshCullMode"
generate "love.graphics.getMeshCullMode"
generate "love.graphics.setPointSize"
generate "love.graphics.getPointSize"
generate "love.graphics.getScissor"
generate "love.graphics.intersectScissor"
generate "love.graphics.getStackDepth"
generate "love.graphics.setStencilState"
generate "love.graphics.getStencilState"
generate "love.graphics.isGammaCorrect"
generate "love.graphics.setWireframe"
generate "love.graphics.isWireframe"
generate "love.graphics.getRendererInfo"
generate "love.graphics.setBackgroundColor", assume: { "lua_istable(L, 1)" => false }, reason: "Ruby passes an Array's numbers apart"
bound_by_hand "love.graphics.setScissor", ground: :cost,
  reason: "chooses its form by a count of the arguments it keeps in a variable and by whether all four are " \
    "nil, and assigns each side in a statement of its own, as love.graphics.setColor does; Lota binds a " \
    "rectangle (set_scissor) and none (reset_scissor)"
bound_by_hand "love.graphics.getCanvas", ground: :cost,
  reason: "returns as many values as it has targets, or a table it builds with pushRenderTarget, which the " \
    "generator does not port; Lota binds whether it returns a table, and each target's fields, which " \
    "Lota::Graphics.canvas returns as an Array"
bound_by_hand "love.graphics.points", ground: :cost,
  reason: "reads its coordinates in a loop over every argument, from a table, or from a table of tables with " \
    "colors; Lota::Graphics.points passes the numbers as one Array, as line, and the table of tables as an " \
    "Array of Arrays"
bound_by_hand "love.graphics.polygon", ground: :cost,
  reason: "reads its coordinates in a loop over every argument after the draw mode, or from a table; " \
    "Lota::Graphics.polygon passes them as one Array, as line"
generate "love.graphics.rotate"
generate "love.graphics.applyTransform"
generate "love.graphics.replaceTransform"
generate "love.graphics.transformPoint"
generate "love.graphics.inverseTransformPoint"
bound_by_hand "love.graphics.setProjection", ground: :cost,
  reason: "reads a Transform, or a matrix layout and its elements at a position it computes (idx) through " \
    "luax_checkmatrix, which reads them in loops from the arguments or from tables; Lota binds a Transform, " \
    "and the layout and the sixteen numbers as an Array"
generate "love.graphics.resetProjection"
generate "love.graphics.getDPIScale"
generate "love.graphics.getPixelWidth"
generate "love.graphics.getPixelHeight"
generate "love.graphics.getPixelDimensions"
generate "love.graphics.flushBatch"
bound_by_hand "love.graphics.captureScreenshot", ground: :ruby,
  reason: "takes a Lua function, a Channel, or a filename, and keeps the function or the file's name to use " \
    "once the frame is presented; Lota binds a Ruby callable and a filename, and Lota::Graphics pushes the " \
    "frame onto a Channel through the callable"
generate "love.graphics.getStats", assume: { "lua_istable(L, 1)" => false }, reason: "Lota returns a frozen record",
  left_out: { "lua_istable 1" => filled }
bound_by_hand "love.graphics.getSupported", ground: :cost,
  reason: "sets a field for each value of an enum, by its name, and skips one with no name (continue); Lota's " \
    "three functions of this kind share one loop over a std::span (set_fields), which the generator would " \
    "write out in each, after it had learned to cast to an enum and to skip",
  left_out: { "lua_istable 1" => filled }
bound_by_hand "love.graphics.getSystemLimits", ground: :cost,
  reason: "sets a field for each value of an enum, as love.graphics.getSupported",
  left_out: { "lua_istable 1" => filled }
bound_by_hand "love.graphics.getTextureFormats", ground: :cost,
  reason: "reads its settings from the fields of a table (luax_checkboolflag, lua_getfield), which " \
    "Lota::Graphics.texture_formats takes as keywords (rule 10), and sets a field for each pixel format, " \
    "as love.graphics.getSupported does for each feature",
  left_out: { "lua_istable 2" => filled }
bound_by_hand "love.graphics.getTextureTypes", ground: :cost,
  reason: "sets a field for each value of an enum, as love.graphics.getSupported",
  left_out: { "lua_istable 1" => filled }
generate "love.graphics.setShader"
generate "love.graphics.getShader"
bound_by_hand "love.graphics.newShader", ground: :ruby,
  reason: "reads its sources from strings, file names, Files, or FileData and its options table in " \
    "w_getShaderSource, " \
    "and rewrites a compile error through _transformGLSLErrorMessages in wrap_Graphics.lua; " \
    "Lota::Graphics::Shader.new ports both to Ruby, and Lota binds the shader from the sources and defines"
bound_by_hand "love.graphics.validateShader", ground: :cost,
  reason: "reads its sources and options through w_getShaderSource, as love.graphics.newShader, and returns " \
    "a message from a catch block, which the generator does not port"
generate "Shader:getWarnings"
generate "Shader:hasUniform"
generate "Shader:hasStage"
generate "Shader:getLocalThreadgroupSize"
generate "Shader:getDebugName"
bound_by_hand "Shader:send", ground: :cost,
  reason: "reads every argument after the name by its Lua type and by the uniform's type, at positions it " \
    "computes, into the uniform's union of memory; Lota binds the values as one Array"
bound_by_hand "Shader:sendColor", ground: :cost,
  reason: "reads its values as Shader:send does, clamped and gamma-corrected"

# love.graphics: meshes, buffers, and particles
bound_by_hand "love.graphics.newComputeShader", ground: :ruby,
  reason: "reads its two sources and options through w_getShaderSource and rewrites a compile error through " \
    "_transformGLSLErrorMessages, as love.graphics.newShader; Lota::Graphics::ComputeShader.new ports both " \
    "through Shader, and Lota binds the shader from the first source and the defines"
bound_by_hand "Mesh:getAttachedAttributes", ground: :cost,
  reason: "builds a table of tables with lua_createtable and lua_setfield, and at the pinned commit sets each " \
    "attribute's table into itself (wrap_Mesh.cpp:412), so it returns an empty table, which Lota returns as an empty Array",
  unraised: {
    "Invalid vertex attribute step." => "raised for an attached attribute whose step has no name " \
      "(wrap_Mesh.cpp:396-398), and Mesh:attachAttribute stores only its default, per-vertex, or a step it read by " \
      "its name (wrap_Mesh.cpp:343-346), so none has one",
  }
bound_by_hand "love.graphics.newBuffer", ground: :cost,
  reason: "reads its format and data from Lua tables of tables, flat tables, Data, or a count, and its settings " \
    "from table fields (luax_newbuffer, luax_checkbufferformat), which the parser does not read; " \
    "Lota::Graphics::Buffer.new reads the keywords and the format and Lota binds the buffer from the " \
    "declarations, the uses, and the content"
bound_by_hand "love.graphics.newMesh", ground: :cost,
  reason: "chooses among three forms by the types of its arguments and reads vertices from Lua tables " \
    "(newStandardMesh, newCustomMesh, newMeshFromBuffers); Lota::Graphics::Mesh.new chooses the form and " \
    "Lota binds each"
generate "love.graphics.drawInstanced"
generate "love.graphics.drawIndirect"
generate "love.graphics.dispatchThreadgroups"
generate "love.graphics.dispatchIndirect"
generate "love.graphics.readbackBuffer"
generate "love.graphics.readbackBufferAsync"
bound_by_hand "love.graphics.copyBuffer", ground: :cost,
  reason: "assigns a size of unsigned arithmetic to a signed variable, which clang-tidy's " \
    "bugprone-narrowing-conversions refuses; Lota binds the arguments after the two buffers as an Array"
bound_by_hand "love.graphics.copyBufferToTexture", ground: :cost,
  reason: "reads its slice only for a texture that is not 2D, so an argument before the optional ones may be " \
    "nil, and sets its rectangle's fields one by one, which clang-tidy's " \
    "bugprone-easily-swappable-parameters refuses in the parameters they come from; Lota binds the " \
    "arguments after the buffer and the texture as an Array"
bound_by_hand "love.graphics.copyTextureToBuffer", ground: :cost,
  reason: "reads its slice only for a texture that is not 2D and its rectangle only when given, as " \
    "love.graphics.copyBufferToTexture; Lota binds the arguments after the texture and the buffer as an Array"
generate_forms "love.graphics.drawFromShader", {
  "draw_from_shader_indexed" => { "luax_istype(L, 1, Buffer::type)" => true },
  "draw_from_shader_primitive" => { "luax_istype(L, 1, Buffer::type)" => false },
}
bound_by_hand "love.graphics.drawFromShaderIndirect", ground: :cost,
  reason: "refuses the name of a primitive type before it reads the Buffer after it, where Rice reads every argument " \
    "first; Lota binds each form, and one that checks the name first"
bound_by_hand "Buffer:setArrayData", ground: :cost,
  reason: "writes from Lua tables or a Data into mapped memory through luax_writebufferdata, reading the stack " \
    "at positions it computes; Lota reads the Arrays Lota::Graphics::Buffer passes"
generate "Buffer:getFormat"
bound_by_hand "Mesh:setVertices", ground: :cost,
  reason: "writes from Lua tables or a Data through luax_writebufferdata, reading the stack at positions it " \
    "computes"
bound_by_hand "Mesh:setVertex", ground: :cost,
  reason: "writes a vertex from a table or from the stack through luax_writebufferdata"
bound_by_hand "Mesh:getVertex", ground: :cost,
  reason: "pushes a computed number of values through luax_readbufferdata"
bound_by_hand "Mesh:setVertexAttribute", ground: :cost,
  reason: "writes an attribute from the stack through luax_writebufferdata"
bound_by_hand "Mesh:getVertexAttribute", ground: :cost,
  reason: "pushes a computed number of values through luax_readbufferdata"
generate "Mesh:getVertexFormat"
generate_forms "Mesh:setAttributeEnabled", {
  "set_attribute_enabled" => { "lua_type(L, 2) == LUA_TSTRING" => true },
  "set_attribute_enabled_at" => { "lua_type(L, 2) == LUA_TSTRING" => false },
}
generate_forms "Mesh:isAttributeEnabled", {
  "attribute_enabled?" => { "lua_type(L, 2) == LUA_TSTRING" => true },
  "attribute_enabled_at?" => { "lua_type(L, 2) == LUA_TSTRING" => false },
}
generate_forms "SpriteBatch:attachAttribute", {
  "attach_buffer" => { "luax_istype(L, 3, Buffer::type)" => true },
  "attach_mesh" => { "luax_istype(L, 3, Buffer::type)" => false },
}
bound_by_hand "Mesh:attachAttribute", ground: :cost,
  reason: "holds an attribute's name in a const char * that it then points at another argument's text, which in " \
    "a binding would point into a std::string that is gone; Lota reads the name and the location by their " \
    "kinds"
bound_by_hand "Mesh:setVertexMap", ground: :cost,
  reason: "chooses its form by its arguments' kinds, a table, a Data, a list on the stack, or nothing " \
    "(lua_istable, luax_istype, lua_gettop); Lota binds the three that remain"
bound_by_hand "Mesh:getVertexMap", ground: :cost,
  reason: "pushes a table built with lua_createtable, or nil"
bound_by_hand "ParticleSystem:setSizes", ground: :cost,
  reason: "reads a count of values from the stack (lua_gettop) and chooses setSize or setSizes by it"
generate "ParticleSystem:getSizes"
bound_by_hand "ParticleSystem:setColors", ground: :cost,
  reason: "reads its colors from Lua tables or from the stack, choosing by lua_istable and lua_gettop"
bound_by_hand "ParticleSystem:getColors", ground: :cost,
  reason: "returns a computed number of tables (return (int) colors.size())"
generate "ParticleSystem:setQuads", list: 2
generate "ParticleSystem:getQuads"
bound_by_hand "Shader:getBufferFormat", ground: :cost,
  reason: "fills in a list of tables as Buffer:getFormat does, but inside a test, from a vector it has a " \
    "pointer to; one binding doesn't repay teaching the generator to look for the loop there"
generate "love.graphics.newParticleSystem"
generate "Buffer:clear"
bound_by_hand "Buffer:isBufferType", ground: :cost,
  reason: "shifts a signed 1 by the buffer usage, which clang-tidy's bugprone-signed-bitwise refuses"
generate "ParticleSystem:setBufferSize"
generate "ParticleSystem:getPosition"
generate "love.graphics.getQuadIndexBuffer"
generate "Buffer:getElementCount"
generate "Buffer:getElementStride"
generate "Buffer:getSize"
generate "Buffer:getDebugName"
generate "Mesh:getVertexCount"
generate "Mesh:detachAttribute"
generate "Mesh:getVertexBuffer"
generate "Mesh:flush"
generate "Mesh:setIndexBuffer"
generate "Mesh:getIndexBuffer"
generate "Mesh:setTexture"
generate "Mesh:getTexture"
generate "Mesh:setDrawMode"
generate "Mesh:getDrawMode"
generate "Mesh:setDrawRange"
generate "Mesh:getDrawRange"
generate "ParticleSystem:clone"
generate "ParticleSystem:setTexture"
generate "ParticleSystem:getTexture"
generate "ParticleSystem:getBufferSize"
generate "ParticleSystem:setInsertMode"
generate "ParticleSystem:getInsertMode"
generate "ParticleSystem:setEmissionRate"
generate "ParticleSystem:getEmissionRate"
generate "ParticleSystem:setEmitterLifetime"
generate "ParticleSystem:getEmitterLifetime"
generate "ParticleSystem:setParticleLifetime"
generate "ParticleSystem:getParticleLifetime"
generate "ParticleSystem:setPosition"
generate "ParticleSystem:moveTo"
generate "ParticleSystem:setEmissionArea"
generate "ParticleSystem:getEmissionArea"
generate "ParticleSystem:setDirection"
generate "ParticleSystem:getDirection"
generate "ParticleSystem:setSpread"
generate "ParticleSystem:getSpread"
generate "ParticleSystem:setSpeed"
generate "ParticleSystem:getSpeed"
generate "ParticleSystem:setLinearAcceleration"
generate "ParticleSystem:getLinearAcceleration"
generate "ParticleSystem:setRadialAcceleration"
generate "ParticleSystem:getRadialAcceleration"
generate "ParticleSystem:setTangentialAcceleration"
generate "ParticleSystem:getTangentialAcceleration"
generate "ParticleSystem:setLinearDamping"
generate "ParticleSystem:getLinearDamping"
generate "ParticleSystem:setSizeVariation"
generate "ParticleSystem:getSizeVariation"
generate "ParticleSystem:setRotation"
generate "ParticleSystem:getRotation"
generate "ParticleSystem:setSpin"
generate "ParticleSystem:getSpin"
generate "ParticleSystem:setSpinVariation"
generate "ParticleSystem:getSpinVariation"
generate "ParticleSystem:setOffset"
generate "ParticleSystem:getOffset"
generate "ParticleSystem:setRelativeRotation"
generate "ParticleSystem:hasRelativeRotation"
generate "ParticleSystem:getCount"
generate "ParticleSystem:start"
generate "ParticleSystem:stop"
generate "ParticleSystem:pause"
generate "ParticleSystem:reset"
generate "ParticleSystem:emit"
generate "ParticleSystem:isActive"
generate "ParticleSystem:isPaused"
generate "ParticleSystem:isStopped"
generate "ParticleSystem:update"

# love.graphics: LÖVE 12's state and readback, and the deprecated forms
generate "love.graphics.setStencilMode"
generate "love.graphics.getStencilMode"
generate "love.graphics.setDefaultMipmapFilter"
generate "love.graphics.getDefaultMipmapFilter"
generate "love.graphics.isLowPowerPreferred"
generate "GraphicsReadback:isComplete"
generate "GraphicsReadback:hasError"
generate "GraphicsReadback:wait"
generate "GraphicsReadback:update"
generate "GraphicsReadback:getBufferData",
  nil_when: "the readback isn't complete, or read a texture (GraphicsReadback.cpp:121-133)"
generate "GraphicsReadback:getImageData",
  nil_when: "the readback isn't complete, or read a buffer (GraphicsReadback.cpp:121-133)"
bound_by_hand "love.graphics.readbackTextureAsync", ground: :cost,
  reason: "reads its slice only for a texture that is not 2D, and its rectangle and destination only when " \
    "given, as love.graphics.readbackTexture; Lota binds the arguments after the texture as an Array, read " \
    "as readbackTexture's"
generate "Texture:getViewFormats"
bound_by_hand "love.graphics.setBlendState", ground: :cost,
  reason: "calls luax_checkblendop and luax_checkblendfactor nine times, which the generator writes out each time, " \
    "past the complexity clang-tidy's readability-function-cognitive-complexity allows; a C++ function for each " \
    "helper would take the generator more code than this one binding saves; Lota binds the names as an Array"
bound_by_hand "love.graphics.getBlendState", ground: :cost,
  reason: "pushes each name through luax_pushblendop and luax_pushblendfactor, helpers the parser does not " \
    "follow, and six nils while blending is off; Lota returns the six as an Array"
bound_by_hand "love.graphics.discard", ground: :cost,
  reason: "reads a table of booleans in a loop at a position it computes (lua_rawgeti, then index -1); Lota " \
    "binds the color, an Array or one value, and the depth and stencil, as an Array"
bound_by_hand "SpriteBatch:addLayer", ground: :cost,
  reason: "reads its layer and then its placement through w_SpriteBatch_addLayer_or_setLayer, at positions " \
    "that depend on whether a Quad comes first, as SpriteBatch:add; Lota binds the layer, the Quad or nil, " \
    "and the nine numbers as an Array or a Transform"
bound_by_hand "SpriteBatch:setLayer", ground: :cost,
  reason: "reads its layer, Quad, and placement as SpriteBatch:addLayer does"
bound_by_hand "love.graphics.getCanvasFormats", ground: :cost,
  reason: "passes one of three lambdas to a helper that sets a field for each pixel format they allow; " \
    "Lota::Graphics.canvas_formats marks it deprecated"
bound_by_hand "love.graphics.getImageFormats", ground: :cost,
  reason: "passes two lambdas to the helper that love.graphics.getCanvasFormats calls; " \
    "Lota::Graphics.image_formats marks it deprecated"
bound_by_hand "love.graphics.newCubeTexture", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds, as love.graphics.newTexture does; " \
    "Lota::Graphics::CubeTexture.new binds every form, and CubeImage.new calls it. Given a list of images of " \
    "six faces, it sets each face of mipmap i from face i, as LÖVE does, and raises where LÖVE reads past " \
    "the six (doc/contributors/upstream/030.md)"
bound_by_hand "love.graphics.newArrayTexture", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds, as love.graphics.newTexture does; " \
    "Lota::Graphics::ArrayTexture.new binds every form, and ArrayImage.new calls it"
bound_by_hand "love.graphics.newVolumeTexture", ground: :cost,
  reason: "chooses among its forms by its arguments' kinds, as love.graphics.newTexture does; " \
    "Lota::Graphics::VolumeTexture.new binds every form, and VolumeImage.new calls it"
bound_by_hand "love.graphics.newTextureView", ground: :cost,
  reason: "reads its settings from a table with lua_getfield, which the generator does not port; " \
    "Lota::Graphics::TextureView.new takes them as keywords, which Lota binds as an Array"
bound_by_hand "Texture:newImageData", ground: :cost,
  reason: "reads its slice only for a texture that is not 2D, and its rectangle only when given, as " \
    "love.graphics.readbackTexture; Lota binds the arguments after the texture as an Array, and " \
    "Lota::Graphics::Texture#new_image_data marks it deprecated",
  unraised: {
    "Cannot find Graphics module." => "raised when no graphics module is open (wrap_Texture.cpp:447-449); only an " \
      "open Lota::Graphics makes a Texture, and Lota::Native.close_modules releases every object before it closes " \
      "a module, so no Texture is left to call it on then",
  }
bound_by_hand "love.graphics.setNewFont", ground: :cost,
  reason: "returns what w_newFont, bound by hand, returns, then sets the font it pushed; " \
    "Lota::Graphics.set_new_font makes the font with Lota::Graphics::Font.new, sets it, returns it, and marks " \
    "itself deprecated"

# love.graphics: video
bound_by_hand "love.graphics._newVideo", ground: :cost,
  reason: "converts a filename or File to a VideoStream through love.video's newVideoStream (luax_convobj); " \
    "Lota::Graphics::Video.new makes the VideoStream with Lota::Video::VideoStream.new, and binds the form " \
    "with a VideoStream"
generate "Video:getStream"
generate "Video:getSource"
generate "Video:_setSource"
generate "Video:getWidth"
generate "Video:getHeight"
generate "Video:getDimensions"
generate "Video:getPixelWidth"
generate "Video:getPixelHeight"
generate "Video:getPixelDimensions"
generate "Video:setFilter"
generate "Video:getFilter"

# love.image
bound_from_lua "ImageData:getWidth"
bound_from_lua "ImageData:getHeight"
bound_from_lua "ImageData:getPixel"
bound_from_lua "ImageData:setPixel"
bound_from_lua "ImageData:mapPixel"
bound_from_lua "ImageData:getDimensions"
bound_from_lua "ImageData:getFormat"
generate "ImageData:clone"
generate "ImageData:encode"
generate "ImageData:paste"
generate "ImageData:isLinear"
generate "ImageData:setLinear"
bound_by_hand "love.image.newImageData", ground: :cost,
  reason: "reads raw bytes from a string with its length or from any Data, which it copies with memcpy, or a " \
    "file through luax_getdata; Lota binds the form that decodes Data, which Lota::Image::ImageData.new " \
    "gives a file name or a File as luax_getdata does, and the form with a size, a pixel format, and " \
    "bytes"
generate "love.image.newCubeFaces"
bound_by_hand "love.image.newCompressedData", ground: :cost,
  reason: "reads its argument through luax_getdata, a file name, a File, or any Data, which the generator " \
    "does not port; Lota::Image::CompressedData.new reads it as luax_getdata does, and Lota binds the Data"
bound_by_hand "love.image.isCompressed", ground: :cost,
  reason: "reads its argument through luax_getdata, as love.image.newCompressedData; Lota::Image.compressed? " \
    "reads it as luax_getdata does, and Lota binds the Data"
generate "CompressedImageData:clone"
generate "CompressedImageData:getWidth"
generate "CompressedImageData:getHeight"
generate "CompressedImageData:getDimensions"
generate "CompressedImageData:getMipmapCount"
generate "CompressedImageData:getFormat"
generate "CompressedImageData:setLinear"
generate "CompressedImageData:isLinear"

# love.joystick
generate "love.joystick.getJoysticks"
bound_by_hand "love.joystick.loadGamepadMappings", ground: :cost,
  reason: "reads a file through luax_getfiledata when LÖVE's filesystem finds one of that name, which the " \
    "generator does not port"
bound_by_hand "love.joystick.saveGamepadMappings", ground: :cost,
  reason: "reads the stack at a position it computes to write the file through luax_convobj; Lota binds the " \
    "string, and Lota::Joystick.save_gamepad_mappings writes it with Lota::Filesystem.write"
generate "love.joystick.getJoystickCount"
generate "love.joystick.setBackgroundEvents"
generate "love.joystick.hasBackgroundEvents"
bound_by_hand "love.joystick.setGamepadMapping", ground: :cost,
  reason: "reads its fourth and fifth arguments in a switch on the input type, which the generator " \
    "does not port"
generate "love.joystick.getGamepadMappingString"
generate "Joystick:isConnected"
generate "Joystick:getName"
generate "Joystick:getID"
generate "Joystick:getGUID"
generate "Joystick:getDeviceInfo"
generate "Joystick:getDevicePowerInfo"
generate "Joystick:getDeviceConnectionState"
generate "Joystick:getJoystickType"
generate "Joystick:getAxisCount"
generate "Joystick:getButtonCount"
generate "Joystick:getHatCount"
generate "Joystick:getAxis"
generate "Joystick:getAxes"
generate "Joystick:getHat"
generate "Joystick:isDown", list: 2
generate "Joystick:setPlayerIndex"
generate "Joystick:getPlayerIndex"
generate "Joystick:isGamepad"
generate "Joystick:getGamepadType"
generate "Joystick:getGamepadAxis"
generate "Joystick:isGamepadDown", list: 2
bound_by_hand "Joystick:getGamepadMapping", ground: :cost,
  reason: "returns none, two, or three values from a switch on the input type, which the generator " \
    "does not port; Lota returns them as an Array, empty for none"
generate "Joystick:getGamepadMappingString"
generate "Joystick:isVibrationSupported"
bound_by_hand "Joystick:setVibration", ground: :cost,
  reason: "the generator reads its left motor into a local where LÖVE checks it, which leaves clang-tidy's " \
    "bugprone-easily-swappable-parameters seeing the left and right motors used apart; Lota reads both in " \
    "the one call, as LÖVE does"
generate "Joystick:getVibration"
generate "Joystick:hasSensor"
generate "Joystick:isSensorEnabled"
generate "Joystick:setSensorEnabled"
generate "Joystick:getSensorData"
generate "Joystick:getConnectedIndex"

# love.keyboard
generate "love.keyboard.isDown", list: 1
generate "love.keyboard.setKeyRepeat"
generate "love.keyboard.hasKeyRepeat"
generate "love.keyboard.setTextInput"
generate "love.keyboard.hasTextInput"
generate "love.keyboard.hasScreenKeyboard"
generate "love.keyboard.isScreenKeyboardVisible"
generate "love.keyboard.isScancodeDown", list: 1
generate "love.keyboard.getScancodeFromKey"
generate "love.keyboard.getKeyFromScancode"
generate "love.keyboard.isModifierActive"

# love.mouse
generate "love.mouse.getSystemCursor"
generate "love.mouse.setCursor"
generate "love.mouse.getX"
generate "love.mouse.getY"
generate "love.mouse.getPosition"
bound_by_hand "love.mouse.getGlobalPosition", ground: :ruby,
  reason: "Mouse::getGlobalPosition leaks SDL_GetDisplays' list and subtracts the origin of every display " \
    "before the pointer's (doc/contributors/upstream/022.md); Lota::Mouse.global_position asks SDL itself, " \
    "frees the list, and subtracts that display's origin alone"
generate "love.mouse.setX"
generate "love.mouse.setY"
generate "love.mouse.setPosition"
generate "love.mouse.isDown", list: 1
generate "love.mouse.setVisible"
generate "love.mouse.isVisible"
generate "love.mouse.setGrabbed"
generate "love.mouse.isGrabbed"
generate "love.mouse.setRelativeMode"
generate "love.mouse.getRelativeMode"
generate "love.mouse.isCursorSupported"
generate "love.mouse.getCursor"
bound_by_hand "love.mouse.newCursor", ground: :cost,
  reason: "reads one image or a table of them, each converted to an ImageData through luax_convobj, and " \
    "releases them in luax_catchexcept's cleanup; Lota::Mouse::Cursor.new makes the ImageData and binds " \
    "the form of an Array of them"
generate "Cursor:getType"

# love.math
bound_by_hand "RandomGenerator:_random", ground: :cost,
  reason: "clang-analyzer's security.insecureAPI.rand takes the port's call to a method named random for the C " \
    "library's random(), so Lota binds the method itself, as random"
bound_from_lua "RandomGenerator:randomNormal"
generate "RandomGenerator:getState"
generate "RandomGenerator:setState"
bound_by_hand "love.math.newTransform", ground: :cost,
  reason: "reads x and y with a check and the rest with a default, which the generator ports as nine parameters " \
    "of one type that clang-tidy's bugprone-easily-swappable-parameters refuses, since the check of y uses it " \
    "apart from the rest; Lota::Math::Transform.new fills in LÖVE's defaults"
generate "Transform:clone"
generate "Transform:inverse"
generate "Transform:inverseOf"
generate "Transform:apply"
generate "Transform:isAffine2DTransform"
generate "Transform:__mul"
generate "Transform:translate"
generate "Transform:rotate"
generate "Transform:scale"
generate "Transform:shear"
generate "Transform:reset"
generate "Transform:setTransformation"
bound_by_hand "Transform:setMatrix", ground: :cost,
  reason: "reads its matrix layout and elements at a position it computes (idx) through luax_checkmatrix, as " \
    "love.graphics.setProjection; Lota binds the layout and the sixteen numbers as an Array"
bound_by_hand "Transform:getMatrix", ground: :cost,
  reason: "pushes its sixteen elements in a loop, which the generator does not port; Lota returns them as an " \
    "Array in the same order"
generate "Transform:transformPoint"
generate "Transform:inverseTransformPoint"
bound_by_hand "love.math.newRandomGenerator", ground: :cost,
  reason: "reads its seed's two halves at a position it computes; Lota binds the generator's constructor"
generate "love.math._getRandomGenerator"
bound_by_hand "RandomGenerator:setSeed", ground: :cost,
  reason: "reads its seed's two halves at a position it computes (luax_checkrandomseed); Lota binds the low " \
    "half and an optional high half"
bound_by_hand "RandomGenerator:getSeed", ground: :cost,
  reason: "pushes the halves of its seed's union (s.b32.low and high), whose fields the headers do not type " \
    "for the generator; Lota binds them as an Array of two Integers"
generate "love.math.newBezierCurve", list: 1
bound_by_hand "love.math.triangulate", ground: :cost,
  reason: "returns a table of tables, which it fills in a loop with six coordinates each; Lota returns an Array " \
    "of Arrays"
generate "love.math.isConvex", list: 1
bound_from_lua "love.math.gammaToLinear"
bound_from_lua "love.math.linearToGamma"
bound_from_lua "love.math.noise"
bound_from_lua "love.math.perlinNoise"
bound_from_lua "love.math.simplexNoise"
generate "BezierCurve:getDegree"
generate "BezierCurve:getDerivative"
generate "BezierCurve:getControlPoint"
generate "BezierCurve:setControlPoint"
generate "BezierCurve:insertControlPoint"
generate "BezierCurve:removeControlPoint"
generate "BezierCurve:getControlPointCount"
generate "BezierCurve:translate"
generate "BezierCurve:rotate"
generate "BezierCurve:scale"
generate "BezierCurve:evaluate"
generate "BezierCurve:getSegment"
generate "BezierCurve:render"
generate "BezierCurve:renderSegment"

# love.physics, as Lota's physics patch leaves it (ext/lota/engine/physics.patch).
generate "Body:getX"
generate "Body:getY"
generate "Body:setX"
generate "Body:setY"
generate "Body:getPosition"
generate "Body:setPosition"
generate "Body:getAngle"
generate "Body:setAngle"
generate "Body:isActive"
generate "Body:isBullet"
generate "Body:setBullet"
generate "Body:isFixedRotation"
generate "Body:setFixedRotation"
generate "Body:isSleepingAllowed"
generate "Body:setSleepingAllowed"
generate "Body:isAwake"
generate "Body:getType"
generate "Body:setType"
generate "Body:isTouching"
generate "Body:getLocalCenter"
generate "Body:getLocalPoint"
generate "Body:getWorldPoint"
generate "Body:getAngularDamping"
generate "Body:getAngularVelocity"
generate "Body:getWorldCenter"
generate "Body:getWorldVector"
generate "Body:getInertia"
generate "Body:getGravityScale"
generate "Body:setGravityScale"
generate "Body:getLinearDamping"
generate "Body:setLinearDamping"
generate "Body:getLinearVelocity"
generate "Body:setLinearVelocity"
generate "Body:getMass"
generate "Body:setMass"
generate "Body:setMassData"
generate "Body:resetMassData"
generate "Body:hasCustomMassData"
generate "Body:applyAngularImpulse"
generate "Body:applyTorque"
generate "Body:isDestroyed"
generate "Body:destroy"
generate "World:getBodyCount"
generate "World:translateOrigin"
generate "World:isLocked"
generate "World:isSleepingAllowed"
generate "World:setSleepingAllowed"
generate "World:getJointCount"
generate "World:setGravity"
generate "World:getContactCount"
generate "World:isDestroyed"
generate "World:destroy"
generate "Shape:getType"
generate "Shape:getChildCount"
generate "Shape:getRadius"
generate "Shape:isSensor"
generate "Shape:setSensor"
generate "Shape:isDestroyed"
generate "Shape:getDensity"
generate "Shape:setDensity"
generate "Shape:getFriction"
generate "Shape:setFriction"
generate "Shape:getRestitution"
generate "Shape:setRestitution"
generate "Shape:testPoint"
generate "Shape:getGroupIndex"
generate "Shape:setGroupIndex"
generate "Shape:destroy"
bound_by_hand "Shape:getShape", ground: :cost,
  reason: "is deprecated and returns its own Shape, which needs no binding; Lota::Physics::Shape#shape marks " \
    "the call through Lota::Deprecation and returns self"
generate "Joint:getType"
generate "Joint:isDestroyed"
generate "Joint:getReactionTorque"
generate "Joint:getCollideConnected"
generate "Joint:destroy"
generate "Contact:getChildren"
generate "Contact:isTouching"
generate "Contact:isEnabled"
generate "Contact:setEnabled"
generate "Contact:getFriction"
generate "Contact:setFriction"
generate "Contact:resetFriction"
generate "Contact:getRestitution"
generate "Contact:setRestitution"
generate "Contact:resetRestitution"
generate "love.physics.setMeter"
generate "love.physics.newWorld"
generate "love.physics.newBody"
generate "love.physics.newCircleBody"
generate "love.physics.newRectangleBody"
generate "love.physics.newPolygonBody", list: 3
generate "love.physics.newEdgeBody"
generate "love.physics.newChainBody", list: 4
bound_by_hand "love.physics.newFixture", ground: :ruby,
  reason: "copies the b2Shape of the Shape it is given (Physics::newAttachedShape), which a destroyed Shape no " \
    "longer has, so LÖVE reads through a null pointer (doc/contributors/upstream/020.md); Lota refuses a " \
    "destroyed Shape first, with Shape's own message, and prints the notice from Ruby"
generate_forms "love.physics.newCircleShape", {
  "new_circle_shape_at_origin" => { "body" => true, "top == 1" => true, "top == 3" => false },
  "new_circle_shape" => { "body" => true, "top == 1" => false, "top == 3" => true },
}, always: { "body" => "Ruby passes nil for the Body of the form that LÖVE deprecated, which has none" }
generate_forms "love.physics.newRectangleShape", {
  "new_rectangle_shape_at_origin" => { "body" => true, "top == 2" => true, "top == 4 || top == 5" => false },
  "new_rectangle_shape" => { "body" => true, "top == 2" => false, "top == 4 || top == 5" => true },
}, always: { "body" => "Ruby passes nil for the Body of the form that LÖVE deprecated, which has none" }
bound_by_hand "love.physics.newEdgeShape", ground: :cost,
  reason: "checks its Body before it finds a vertex missing, and raises TypeError for that, where Rice raises " \
    "ArgumentError first, so Lota binds the numbers as an Array; one binding doesn't repay teaching the " \
    "generator that"
generate "love.physics.newPolygonShape", list: 2, assume: { "body" => true },
  reason: "Ruby passes nil for the Body of the form that LÖVE deprecated, which has none"
generate "love.physics.newChainShape", list: 3, assume: { "body" => true },
  reason: "Ruby passes nil for the Body of the form that LÖVE deprecated, which has none"
generate "love.physics.newDistanceJoint"
generate "love.physics.newFrictionJoint", assume: { "lua_gettop(L) >= 6" => true },
  reason: "Ruby passes the first Body's anchor again for the form that takes one anchor for both"
generate "love.physics.newGearJoint"
generate "love.physics.newMotorJoint"
generate "love.physics.newMouseJoint"
generate "love.physics.newPrismaticJoint", assume: { "lua_gettop(L) >= 8" => true },
  reason: "Ruby passes the first Body's anchor again for the form that takes one anchor for both"
generate "love.physics.newPulleyJoint"
generate "love.physics.newRevoluteJoint", assume: { "lua_gettop(L) >= 6" => true },
  reason: "Ruby passes the first Body's anchor again for the form that takes one anchor for both"
generate "love.physics.newRopeJoint"
generate "love.physics.newWeldJoint", assume: { "lua_gettop(L) >= 6" => true },
  reason: "Ruby passes the first Body's anchor again for the form that takes one anchor for both"
generate "love.physics.newWheelJoint", assume: { "lua_gettop(L) >= 8" => true },
  reason: "Ruby passes the first Body's anchor again for the form that takes one anchor for both"
bound_by_hand "love.physics.getDistance", ground: :cost,
  reason: "passes the lua_State to Physics::getDistance, which Lota's physics patch makes take two Shapes and " \
    "return the distance and points"
generate "love.physics.getMeter"
generate "love.physics.computeLinearStiffness"
generate "love.physics.computeLinearFrequency"
generate "love.physics.computeAngularStiffness"
generate "love.physics.computeAngularFrequency"
generate "Body:getWorld"
generate "Body:getShape"
generate "Body:getShapes"
generate "Body:getJoints"
generate "Body:getContacts"
bound_by_hand "Body:getFixtures", ground: :cost,
  reason: "is a deprecated name for getShapes, whose binding Lota::Physics::Body#fixtures calls after it marks " \
    "the call through Lota::Deprecation; a binding that is generated would be a second one of getShapes"
generate "Body:getMassData"
bound_by_hand "Body:getWorldPoints", ground: :cost,
  reason: "passes the lua_State to Body::getWorldPoints, which Lota's physics patch makes transform a " \
    "std::vector; Lota binds the points as an Array"
bound_by_hand "Body:getLocalPoints", ground: :cost,
  reason: "passes the lua_State to Body::getLocalPoints, as Body:getWorldPoints"
bound_by_hand "Body:setUserData", ground: :ruby,
  reason: "passes the lua_State to Body::setUserData, which held a Lua Reference; Lota's physics patch makes it " \
    "take Reference.h's Reference, which Lota implements for a Ruby value"
bound_by_hand "Body:getUserData", ground: :ruby,
  reason: "passes the lua_State to Body::getUserData, as Body:setUserData"
bound_by_hand "Body:applyForce", ground: :cost,
  reason: "takes a fifth more time at a point as a generated binding, whose parameters Rice reads one by one; Lota " \
    "binds the numbers and the flag after the force as an Array"
bound_by_hand "Body:applyLinearImpulse", ground: :cost,
  reason: "has the forms of Body:applyForce, and shares Lota's reading of them"
bound_by_hand "World:update", ground: :ruby,
  reason: "passes the lua_State to World::setCallbacksL, for Lua's coroutines, which Lota's physics patch " \
    "removes"
bound_by_hand "World:setCallbacks", ground: :ruby,
  reason: "passes the lua_State to World::setCallbacks, which keeps up to four Lua functions; Lota's physics " \
    "patch makes it take Reference.h's ContactFunctions, which Lota implements for Ruby callables, and " \
    "Lota::Physics::World#callbacks= takes them as one Array"
bound_by_hand "World:getCallbacks", ground: :ruby,
  reason: "passes the lua_State to World::getCallbacks, which Lota's physics patch makes give back its four " \
    "ContactFunctions, whose Ruby callables Lota returns"
bound_by_hand "World:setContactFilter", ground: :ruby,
  reason: "passes the lua_State to World::setContactFilter, which keeps a Lua function; Lota's physics patch " \
    "makes it take Reference.h's ContactFilterFunction, which Lota implements for a Ruby callable"
bound_by_hand "World:getContactFilter", ground: :ruby,
  reason: "passes the lua_State to World::getContactFilter, as World:getCallbacks"
generate "World:getBodies"
generate "World:getJoints"
generate "World:getContacts"
generate "World:getGravity"
bound_by_hand "World:getShapesInArea", ground: :cost,
  reason: "passes the lua_State to World::getShapesInArea, which Lota's physics patch makes take its numbers " \
    "and return a std::vector"
bound_by_hand "World:queryShapesInArea", ground: :ruby,
  reason: "passes the lua_State to World::queryShapesInArea, which calls a Lua function; Lota's physics patch " \
    "makes it call Reference.h's QueryFunction, which Lota implements for the block"
bound_by_hand "World:queryBoundingBox", ground: :cost,
  reason: "is a deprecated name for queryShapesInArea, whose binding Lota::Physics::World#query_bounding_box " \
    "calls after it marks the call through Lota::Deprecation; a binding that is generated would be a " \
    "second one of queryShapesInArea"
bound_by_hand "World:rayCast", ground: :ruby,
  reason: "passes the lua_State to World::rayCast, which calls a Lua function; Lota's physics patch makes it " \
    "call Reference.h's RayCastFunction, which Lota implements for the block"
bound_by_hand "World:rayCastAny", ground: :cost,
  reason: "passes the lua_State to World::rayCastAny, which Lota's physics patch makes take its numbers and " \
    "return the Shape it hit"
bound_by_hand "World:rayCastClosest", ground: :cost,
  reason: "passes the lua_State to World::rayCastClosest, as World:rayCastAny"
generate "Shape:getBody"
generate "Shape:getFilterData"
bound_by_hand "Shape:setCategory", ground: :cost,
  reason: "passes the lua_State to Shape::setCategory, which reads every argument or a table; Lota's physics " \
    "patch makes it take a std::vector, which Lota binds as an Array"
generate "Shape:getCategory"
bound_by_hand "Shape:setMask", ground: :cost,
  reason: "passes the lua_State to Shape::setMask, as Shape:setCategory"
generate "Shape:getMask"
bound_by_hand "Shape:computeAABB", ground: :cost,
  reason: "reads its arguments in the engine's code (Shape.cpp), with their positions and defaults, where " \
    "Lota's physics patch has it take numbers and fill four floats; the generator would have to read " \
    "LÖVE's method and the patch's side by side, for the twelve functions like it, which differ in what " \
    "they give back"
bound_by_hand "Shape:getBoundingBox", ground: :cost,
  reason: "passes the lua_State to Shape::getBoundingBox, as Shape:computeAABB"
bound_by_hand "Shape:computeMass", ground: :cost,
  reason: "passes the lua_State to Shape::computeMass, as Shape:computeAABB"
generate "Shape:getMassData"
bound_by_hand "Shape:rayCast", ground: :cost,
  reason: "passes the lua_State to Shape::rayCast, which chooses its form by whether argument 7 is given; " \
    "Lota's physics patch makes it take its numbers, which Lota binds as two Arrays"
bound_by_hand "Shape:setUserData", ground: :ruby,
  reason: "passes the lua_State to Shape::setUserData, as Body:setUserData"
bound_by_hand "Shape:getUserData", ground: :ruby,
  reason: "passes the lua_State to Shape::getUserData, as Body:setUserData"
generate "Joint:getBodies"
generate "Joint:getAnchors"
bound_by_hand "Joint:getReactionForce", ground: :cost,
  reason: "passes the lua_State to Joint::getReactionForce, which Lota's physics patch makes take its step and " \
    "fill two floats"
bound_by_hand "Joint:setUserData", ground: :ruby,
  reason: "passes the lua_State to Joint::setUserData, as Body:setUserData"
bound_by_hand "Joint:getUserData", ground: :ruby,
  reason: "passes the lua_State to Joint::getUserData, as Body:setUserData"
generate "Contact:getShapes"
bound_by_hand "Contact:getFixtures", ground: :cost,
  reason: "is a deprecated name for getShapes, whose binding Lota::Physics::Contact#fixtures calls after it " \
    "marks the call through Lota::Deprecation; a binding that is generated would be a second one of " \
    "getShapes"
generate "Contact:getNormal"
generate "Contact:getPositions"
generate "Body:getTransform"
generate "Body:setTransform"
generate "Body:getKinematicState"
generate "Body:setKinematicState"
generate "Body:setAngularVelocity"
generate "Body:setInertia"
generate "Body:setAngularDamping"
generate "Body:getLocalVector"
generate "Body:getLinearVelocityFromWorldPoint"
generate "Body:getLinearVelocityFromLocalPoint"
generate "Body:setActive"
generate "Body:setAwake"
generate "Shape:setFilterData"
generate "CircleShape:getRadius"
generate "CircleShape:setRadius"
generate "CircleShape:getPoint"
generate "CircleShape:setPoint"
generate "ChainShape:setNextVertex"
generate "ChainShape:setPreviousVertex"
generate "ChainShape:getNextVertex"
generate "ChainShape:getPreviousVertex"
generate "ChainShape:getChildEdge"
generate "ChainShape:getVertexCount"
generate "ChainShape:getPoint"
generate "EdgeShape:setNextVertex"
generate "EdgeShape:setPreviousVertex"
generate "EdgeShape:getNextVertex"
generate "EdgeShape:getPreviousVertex"
generate "PolygonShape:validate"
generate "PolygonShape:getPoints"
generate "EdgeShape:getPoints"
bound_by_hand "ChainShape:getPoints", ground: :cost,
  reason: "pushes a computed number of values in a loop, one pair for each vertex; Lota returns them as an Array",
  unraised: {
    "Too many return values" => "raised when Lua's stack has no room for two numbers a vertex (lua_checkstack, " \
      "wrap_ChainShape.cpp:113-114); Lota returns one Array, which has no such limit",
  }
generate "Contact:setTangentSpeed"
generate "Contact:getTangentSpeed"
generate "Contact:isDestroyed"
generate "DistanceJoint:setLength"
generate "DistanceJoint:getLength"
generate "DistanceJoint:setStiffness"
generate "DistanceJoint:getStiffness"
generate "DistanceJoint:setDamping"
generate "DistanceJoint:getDamping"
generate "FrictionJoint:setMaxForce"
generate "FrictionJoint:getMaxForce"
generate "FrictionJoint:setMaxTorque"
generate "FrictionJoint:getMaxTorque"
generate "GearJoint:setRatio"
generate "GearJoint:getRatio"
generate "GearJoint:getJoints"
generate "MotorJoint:setLinearOffset"
generate "MotorJoint:setAngularOffset"
generate "MotorJoint:getAngularOffset"
generate "MotorJoint:setMaxForce"
generate "MotorJoint:getMaxForce"
generate "MotorJoint:setMaxTorque"
generate "MotorJoint:getMaxTorque"
generate "MotorJoint:setCorrectionFactor"
generate "MotorJoint:getCorrectionFactor"
generate "MotorJoint:getLinearOffset"
generate "PrismaticJoint:getJointTranslation"
generate "PrismaticJoint:getJointSpeed"
generate "PrismaticJoint:setMotorEnabled"
generate "PrismaticJoint:isMotorEnabled"
generate "PrismaticJoint:setMaxMotorForce"
generate "PrismaticJoint:setMotorSpeed"
generate "PrismaticJoint:getMotorSpeed"
generate "PrismaticJoint:getMotorForce"
generate "PrismaticJoint:getMaxMotorForce"
generate "PrismaticJoint:setLimitsEnabled"
generate "PrismaticJoint:areLimitsEnabled"
generate "PrismaticJoint:setUpperLimit"
generate "PrismaticJoint:setLowerLimit"
generate "PrismaticJoint:setLimits"
generate "PrismaticJoint:getLowerLimit"
generate "PrismaticJoint:getUpperLimit"
generate "PrismaticJoint:getReferenceAngle"
generate "PrismaticJoint:getLimits"
generate "PrismaticJoint:getAxis"
generate "PulleyJoint:getLengthA"
generate "PulleyJoint:getLengthB"
generate "PulleyJoint:getRatio"
generate "PulleyJoint:getGroundAnchors"
generate "RevoluteJoint:getJointAngle"
generate "RevoluteJoint:getJointSpeed"
generate "RevoluteJoint:setMotorEnabled"
generate "RevoluteJoint:isMotorEnabled"
generate "RevoluteJoint:setMaxMotorTorque"
generate "RevoluteJoint:setMotorSpeed"
generate "RevoluteJoint:getMotorSpeed"
generate "RevoluteJoint:getMotorTorque"
generate "RevoluteJoint:getMaxMotorTorque"
generate "RevoluteJoint:setLimitsEnabled"
generate "RevoluteJoint:areLimitsEnabled"
generate "RevoluteJoint:setUpperLimit"
generate "RevoluteJoint:setLowerLimit"
generate "RevoluteJoint:setLimits"
generate "RevoluteJoint:getLowerLimit"
generate "RevoluteJoint:getUpperLimit"
generate "RevoluteJoint:getReferenceAngle"
generate "RevoluteJoint:getLimits"
generate "RopeJoint:getMaxLength"
generate "RopeJoint:setMaxLength"
generate "WeldJoint:setStiffness"
generate "WeldJoint:getStiffness"
generate "WeldJoint:setDamping"
generate "WeldJoint:getDamping"
generate "WeldJoint:getReferenceAngle"
generate "WheelJoint:getJointTranslation"
generate "WheelJoint:getJointSpeed"
generate "WheelJoint:setMotorEnabled"
generate "WheelJoint:isMotorEnabled"
generate "WheelJoint:setMotorSpeed"
generate "WheelJoint:getMotorSpeed"
generate "WheelJoint:setMaxMotorTorque"
generate "WheelJoint:getMaxMotorTorque"
generate "WheelJoint:getMotorTorque"
generate "WheelJoint:setSpringStiffness"
generate "WheelJoint:getSpringStiffness"
generate "WheelJoint:setSpringDamping"
generate "WheelJoint:getSpringDamping"
generate "WheelJoint:setStiffness"
generate "WheelJoint:getStiffness"
generate "WheelJoint:setDamping"
generate "WheelJoint:getDamping"
generate "WheelJoint:getAxis"
generate "MouseJoint:setTarget"
generate "MouseJoint:getTarget"
generate "MouseJoint:setMaxForce"
generate "MouseJoint:getMaxForce"
generate "MouseJoint:setStiffness"
generate "MouseJoint:getStiffness"
generate "MouseJoint:setDamping"
generate "MouseJoint:getDamping"

# love.sensor
generate "love.sensor.hasSensor"
generate "love.sensor.isEnabled"
generate "love.sensor.setEnabled"
generate "love.sensor.getData"
generate "love.sensor.getName"

# love.sound
bound_by_hand "love.sound.newDecoder", ground: :cost,
  reason: "chooses among its forms by its argument's kind (luax_cangetfile, luax_istype), where Rice passes " \
    "one C++ type for each argument; Lota binds a filename and a File, each with its stream type, and Data, " \
    "but not another Stream, which no Lota class but File is"
bound_by_hand "love.sound.newSoundData", ground: :cost,
  reason: "passes the lua_State to w_newDecoder, which the parser does not read; Lota binds the form with " \
    "numbers and the form with a Decoder, which Lota::Sound::SoundData.new makes first from a filename or a " \
    "FileData and the buffer size and stream type after it, through Lota::Sound::Decoder.new, as LÖVE does"
generate "Decoder:decode"
generate "Decoder:clone"
generate "SoundData:clone"
generate "SoundData:slice"
bound_from_lua "SoundData:getSample",
  note: "divides in double precision, where the C++ wrap function divides in a float"
bound_from_lua "SoundData:setSample",
  note: "multiplies in double precision and stores through LuaJIT's conversions"
bound_from_lua "SoundData:getChannelCount"
bound_from_lua "SoundData:getBitDepth"
bound_from_lua "SoundData:getSampleRate"
bound_from_lua "SoundData:getSampleCount"
bound_from_lua "SoundData:getDuration"
generate "SoundData:copyFrom"
generate "Data:getSize"
bound_by_hand "Data:getString", ground: :cost,
  reason: "pushes its bytes with lua_pushlstring from a pointer it computes with a C-style cast and pointer " \
    "arithmetic, which clang-tidy refuses; Lota reads the same bytes through a std::span"
bound_by_hand "Data:performAtomic", ground: :ruby,
  reason: "calls its function with lua_pcall while it holds the Data's mutex; Lota calls the block while " \
    "it holds a lock of its own on the Data, which keeps out every other perform_atomic, but not the " \
    "engine's C++ that takes the mutex, since a thread that waited for that mutex would hold Ruby's GVL " \
    "and could stop the block's thread and the collector for good (ext/lota/native/data.cpp, Holds)"
bound_by_hand "Data:getFloat", ground: :cost,
  reason: "returns w_Data_getT<float>, a template that reads through a pointer it casts the Data's bytes to, " \
    "which clang-tidy refuses; Lota's template, which its eight functions share, copies through a " \
    "std::span"
bound_by_hand "Data:getDouble", ground: :cost,
  reason: "returns w_Data_getT<double>, as Data:getFloat"
bound_by_hand "Data:getInt8", ground: :cost,
  reason: "returns w_Data_getT<int8>, as Data:getFloat"
bound_by_hand "Data:getInt16", ground: :cost,
  reason: "returns w_Data_getT<int16>, as Data:getFloat"
bound_by_hand "Data:getInt32", ground: :cost,
  reason: "returns w_Data_getT<int32>, as Data:getFloat"
bound_by_hand "Data:getUInt8", ground: :cost,
  reason: "returns w_Data_getT<uint8>, as Data:getFloat"
bound_by_hand "Data:getUInt16", ground: :cost,
  reason: "returns w_Data_getT<uint16>, as Data:getFloat"
bound_by_hand "Data:getUInt32", ground: :cost,
  reason: "returns w_Data_getT<uint32>, as Data:getFloat"
bound_by_hand "Data:getPointer", ground: :ruby,
  reason: "pushes its bytes' address as a lightuserdata (lua_pushlightuserdata), which Ruby has no kind of; Lota " \
    "gives the address as an Integer, which Lota::Data#pointer makes a Fiddle::Pointer"
bound_from_lua "Data:getFFIPointer",
  note: "LuaJIT's FFI pointer is Fiddle's in Ruby: Lota::Data#ffi_pointer makes a Fiddle::Pointer of the address " \
    "Data:getPointer gives, with the Data's size"
generate "Decoder:getChannelCount"
generate "Decoder:getBitDepth"
generate "Decoder:getSampleRate"
generate "Decoder:getDuration"
generate "Decoder:seek"

# love.system
generate "love.system.setClipboardText"
generate "love.system.getClipboardText"
generate "love.system.getOS"
generate "love.system.getProcessorCount"
generate "love.system.getMemorySize"
generate "love.system.getPowerInfo"
generate "love.system.openURL"
generate "love.system.vibrate"
generate "love.system.hasBackgroundMusic"
generate "love.system.getPreferredLocales"

# Why love.thread's functions are bound by hand.
love_thread = "ports Channel.cpp and LuaThread.cpp to hold Ruby values that Ractors share and to wait without " \
  "Ruby's GVL, which the generator does not write; Lota::Thread makes each value shareable first"

# Why a value for another thread can't be a raw pointer, which LÖVE's Variant
# carries as a light userdata.
no_pointer = "#{love_thread}. It refuses a Fiddle::Pointer, since Fiddle isn't safe outside Ruby's main Ractor, so no " \
  "thread could read it; a game passes the Data, which crosses as itself"

# love.thread. LÖVE's Channel and LuaThread hold Lua values and run Lua
# states, so the engine's source lists leave them out, and
# ext/lota/native/thread.cpp ports them to hold Ruby values and to keep the
# state of the Ractor that runs a thread's code (ADR 007).
bound_by_hand "love.thread.newThread", ground: :ruby, reason: love_thread
bound_by_hand "love.thread.newChannel", ground: :ruby, reason: love_thread
bound_by_hand "love.thread.getChannel", ground: :ruby, reason: love_thread
bound_by_hand "LuaThread:start", ground: :ruby, reason: no_pointer
bound_by_hand "LuaThread:wait", ground: :ruby, reason: love_thread
bound_by_hand "LuaThread:getError", ground: :ruby, reason: love_thread
bound_by_hand "LuaThread:isRunning", ground: :ruby, reason: love_thread
bound_by_hand "Channel:push", ground: :ruby, reason: no_pointer
bound_by_hand "Channel:supply", ground: :ruby, reason: no_pointer
bound_by_hand "Channel:pop", ground: :ruby, reason: love_thread
bound_by_hand "Channel:demand", ground: :ruby, reason: love_thread
bound_by_hand "Channel:peek", ground: :ruby, reason: love_thread
bound_by_hand "Channel:getCount", ground: :ruby, reason: love_thread
bound_by_hand "Channel:hasRead", ground: :ruby, reason: love_thread
bound_by_hand "Channel:clear", ground: :ruby, reason: love_thread
bound_by_hand "Channel:performAtomic", ground: :ruby, reason: love_thread

# love.timer
generate "love.timer.step"
generate "love.timer.getDelta"
bound_by_hand "love.timer.sleep", ground: :ruby,
  reason: "sleeps with Ruby's GVL released, as Ruby's own sleep does, so the other threads of its Ractor run " \
    "meanwhile, and so does Ruby's collector, which waits for every Ractor that holds its GVL; the generator " \
    "writes no binding that releases it"
generate "love.timer.getFPS"
generate "love.timer.getAverageDelta"
generate "love.timer.getTime"

# love.touch
bound_by_hand "love.touch.getTouches", ground: :ruby,
  reason: "pushes each touch's id as a light userdata, and leaves out the touches of another device type than " \
    "the one it's given; Lota returns the ids as an Array of Integers"
# luax_checktouchid (wrap_Touch.cpp:36-42) asks for the light userdata that
# getTouches pushes, which Lota gives Ruby as an Integer.
NOT_A_TOUCH_ID = { "touch id" => "Lota::Touch raises TypeError naming Integer for an id that is not one" }.freeze
generate "love.touch.getPosition", unraised: NOT_A_TOUCH_ID
generate "love.touch.getPressure", unraised: NOT_A_TOUCH_ID
generate "love.touch.getDeviceType", unraised: NOT_A_TOUCH_ID
generate "love.touch.isMouse", unraised: NOT_A_TOUCH_ID

# love.video
bound_by_hand "love.video.newVideoStream", ground: :cost,
  reason: "reads a filename or a File through luax_getfile, a helper of wrap_Filesystem.cpp the parser does " \
    "not follow, and opens the File before making the stream; Lota binds the form with each"
bound_by_hand "VideoStream:setSync", ground: :cost,
  reason: "chooses among a Source, a VideoStream, and nil by their Lua types (luax_istype), and makes a " \
    "FrameSync of LÖVE's for each, which the generator does not port; Lota binds each form"
generate "VideoStream:getFilename"
generate "VideoStream:play"
generate "VideoStream:pause"
generate "VideoStream:seek"
generate "VideoStream:rewind"
generate "VideoStream:tell"
generate "VideoStream:isPlaying"

# love.window
generate "love.window.getSafeArea"
generate "love.window.getDesktopDimensions"
bound_by_hand "love.window.getMode", ground: :cost,
  reason: "fills in a table with every setting, each by a name that settingName looks up at run time; Lota has " \
    "no binding for it alone, but fills the WindowSettings that Lota::Window.update_mode reads too, which " \
    "Lota::Window.mode makes a frozen Data",
  left_out: { "lua_istable 1" => filled }
bound_by_hand "love.window.updateMode", ground: :cost,
  reason: "reads its settings at a position it computes (idx) through readWindowSettings, which the parser " \
    "does not read; Lota reads the window's settings into a WindowSettings, and Lota::Window.update_mode " \
    "reads its keywords into it as set_mode does"
generate "love.window.setTitle"
generate "love.window.getTitle"
generate "love.window.isOpen"
generate "love.window.isHighDPIAllowed"
generate "love.window.getDisplayCount"
generate "love.window.getDisplayName"
generate "love.window.getDisplayOrientation"
generate "love.window.setFullscreen"
generate "love.window.setPosition"
generate "love.window.getPosition"
generate "love.window.setIcon"
generate "love.window.getIcon"
generate "love.window.getVSync"
generate "love.window.setDisplaySleepEnabled"
generate "love.window.isDisplaySleepEnabled"
generate "love.window.hasFocus"
generate "love.window.hasMouseFocus"
generate "love.window.isVisible"
generate "love.window.isOccluded"
generate "love.window.getDPIScale"
generate "love.window.getNativeDPIScale"
generate "love.window.toPixels"
generate "love.window.fromPixels"
generate "love.window.minimize"
generate "love.window.maximize"
generate "love.window.restore"
generate "love.window.focus"
generate "love.window.isMaximized"
generate "love.window.isMinimized"
generate "love.window.requestAttention"
generate "love.window.getSystemTheme"
bound_by_hand "love.window.getPointer", ground: :ruby,
  reason: "pushes SDL's window handle as a lightuserdata (lua_pushlightuserdata), as Data:getPointer pushes its " \
    "address; Lota gives the address as an Integer, which Lota::Window.pointer makes a Fiddle::Pointer"
generate "love.window.getFullscreen"
generate "love.window.getFullscreenModes"
generate "love.window.setVSync", assume: { "lua_type(L, 1) == LUA_TBOOLEAN" => false },
  reason: "Lota::Window.vsync= makes a boolean the 1 or 0 LÖVE makes of it"
generate "love.window.close"
bound_by_hand "love.window.showMessageBox", ground: :cost,
  reason: "chooses between its forms by whether its third argument is a table, which also holds the " \
    "enterbutton and escapebutton settings; Lota binds each form as a function of its own"
bound_by_hand "love.window.showFileDialog", ground: :ruby,
  reason: "keeps its function in a Reference that a C++ callback calls from the event pump, and reads its " \
    "filters from a table with lua_next; Lota::Window.show_file_dialog fills a FileDialogData from its " \
    "keywords and keeps the callable as a root of Ruby's collector until the callback calls it"
bound_by_hand "love.window.setMode", ground: :cost,
  reason: "reads its settings table through readWindowSettings, which Lota::Window.set_mode ports to Ruby"
generate "Font:getHeight"
generate "Font:getLineHeight"
generate "Font:setLineHeight"
generate "Font:getAscent"
generate "Font:getDescent"
generate "Font:getBaseline"
generate "Font:getDPIScale"
generate "Font:setFilter"
generate "Font:getFilter"
generate_forms "Font:getWidth", {
  "text_width" => { "lua_type(L, 2) == LUA_TSTRING" => true },
  "glyph_width" => { "lua_type(L, 2) == LUA_TSTRING" => false },
}
generate_forms "Font:getKerning", {
  "text_kerning" => { "lua_type(L, 2) == LUA_TSTRING" => true },
  "glyph_kerning" => { "lua_type(L, 2) == LUA_TSTRING" => false },
}
bound_by_hand "Font:hasGlyphs", ground: :cost,
  reason: "reads each of its arguments as a string or a number, at positions it computes; Lota binds each " \
    "form, which Lota::Graphics::Font#glyphs? calls for each argument"
bound_by_hand "Font:getWrap", ground: :cost,
  reason: "reads colored text through luax_checkcoloredstring and returns its lines as a table it fills in " \
    "a loop"
bound_by_hand "Font:setFallbacks", ground: :cost,
  reason: "reads every argument after the first as a Font, at positions it computes; Lota binds an Array " \
    "of them"
generate "love.filesystem.openFile"
generate "love.filesystem.openNativeFile"
generate "File:close"
generate "File:getSize"
generate "File:open"
generate "File:isOpen"
bound_by_hand "File:read", ground: :cost,
  reason: "pushes the bytes it read as a string with their length or as a FileData, as love.filesystem.read; " \
    "Lota reads the container type as a parameter that may be nil"
bound_by_hand "File:write", ground: :ruby,
  reason: "reads its argument as a string or a Data (lua_isstring, luax_istype); Lota binds each form, " \
    "and writes no more bytes than the string or Data holds, where LÖVE reads past its end for a larger " \
    "size, since Ruby reads no memory past a String"
bound_by_hand "File:lines", ground: :ruby,
  reason: "returns an iterator, a C closure over the File (w_File_lines_i), as love.filesystem.lines; " \
    "Lota binds the iterator's class, which reads from the File and restores its position"
generate "File:flush"
generate "File:isEOF"
generate "File:tell"
bound_by_hand "File:seek", ground: :cost,
  reason: "casts its position to uint64, which File::seek takes as an int64, a conversion clang-tidy's " \
    "bugprone-narrowing-conversions refuses; Lota casts it to int64 once, which gives the same integer for each " \
    "position LÖVE lets through, from 0 to 2^53"
generate "File:setBuffer"
generate "File:getBuffer"
generate "File:getMode"
generate "File:getFilename"
generate "File:getExtension"
generate "FileData:getFilename"
generate "FileData:getExtension"
bound_by_hand "love.graphics.newImageFont", ground: :cost,
  reason: "converts its arguments to a Rasterizer through luax_convobj, reading the stack at the positions it " \
    "computes; Lota::Graphics::ImageFont.new converts the image to an ImageData and binds the Rasterizer " \
    "made from it, with its glyphs, extra spacing, and DPI scale, or takes a Rasterizer as it is"
bound_by_hand "love.graphics.newTextBatch", ground: :cost,
  reason: "reads its text through luax_checkcoloredstring, as love.graphics.print; Lota binds the form with the " \
    "text as an Array and the form without it"
bound_by_hand "love.graphics.newText", ground: :cost,
  reason: "is a deprecated name for newTextBatch, whose binding Lota::Graphics::Text.new calls, through " \
    "Lota::Graphics::TextBatch.new, after it marks the call through Lota::Deprecation"
bound_by_hand "TextBatch:set", ground: :cost,
  reason: "reads its text through luax_checkcoloredstring, as love.graphics.print; Lota reads it as an Array"
bound_by_hand "TextBatch:setf", ground: :cost,
  reason: "reads its alignment before its text, and Lota's Ruby reads a text with its colors before it calls a " \
    "binding; Lota's binding calls back for the text once it has checked the alignment, so that LÖVE's " \
    "error comes first"
bound_by_hand "TextBatch:add", ground: :cost,
  reason: "reads the nine numbers of its placement one by one (luaL_optnumber), and not in a call that also " \
    "takes a Transform; Lota binds each form, with the numbers as an Array"
bound_by_hand "TextBatch:addf", ground: :cost,
  reason: "reads its text through luax_checkcoloredstring and its placement as TextBatch:add does"
generate "TextBatch:clear"
generate "TextBatch:setFont"
generate "TextBatch:getFont"
generate "TextBatch:getWidth"
generate "TextBatch:getHeight"
generate "TextBatch:getDimensions"
