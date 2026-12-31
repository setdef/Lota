# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "bindings_helper"
require_relative "../../native/extra_arguments"

# The generator ports listed wrap functions to Rice bindings, and its
# drift gate fails when the committed files differ from what it writes.
class GeneratorTest < Minitest::Test
  include BindingsHelper
  include TreeHelper

  def port(love_name, arguments: nil, assume: {}, main_thread: nil)
    binding = Bindings::BindingList::Generated.new(love_name:, arguments:, assume:, reason: nil)
    entry = entry(love_name)
    Bindings::Port.new(entry, binding, native_name: "native", types: BindingsHelper.types,
      module_class: entry.function.wrap.instance_class, helpers: survey.catalog.helpers, main_thread:,
      guards: survey.catalog.guards, checks: survey.catalog.checks, optional_helpers: survey.catalog.optional_helpers)
  end

  # w_setLineStyle checks the name before it reaches the module, as the
  # port does: LÖVE's statements, in LÖVE's order.
  def test_a_port_keeps_lovees_statements_in_order
    code = port("love.graphics.setLineStyle").definition

    assert_includes code, "void w_setLineStyle(const TextOrNumber &style)"
    assert_operator code.index("raise_enum_error(\"line style\", Graphics::getConstants(style_value), style)"), :<,
      code.index("instance()->setLineStyle(style_value)")
  end

  # w_setDefaultFilter reads its magnification filter only when given
  # (luaL_optstring), and Rice converts it once, so the binding takes it
  # by reference, as it takes a String it always reads.
  def test_an_optional_string_is_taken_by_reference
    port = port("love.graphics.setDefaultFilter")

    assert_includes port.definition, "const std::optional<TextOrNumber> &magstr"
    assert_includes port.registration, %(Rice::Arg("magstr") = std::optional<TextOrNumber>())
  end

  # Timer::getTime is static, and clang-tidy's
  # readability-static-accessed-through-instance refuses it called through
  # instance(), so the port calls it on the class and keeps the call
  # through instance() for a method that is not static.
  def test_a_static_method_is_called_on_its_class
    assert_includes port("love.timer.getTime").definition, "return Timer::getTime();"
    assert_includes port("love.timer.getFPS").definition, "return instance()->getFPS();"
  end

  # Source::getConstant is static too, and w_Source_tell calls it through
  # the Source it is called on (wrap_Source.cpp:127).
  def test_a_static_method_called_through_the_methods_object_is_called_on_its_class
    code = port("Source:tell").definition

    assert_includes code, "!Source::getConstant(unit, u)"
    assert_includes code, "return t.tell(u);"
  end

  # LÖVE casts with (size_t) offset, (uint32) arg1, and int(size), and
  # clang-tidy's modernize-avoid-c-style-cast refuses each, so the port
  # writes a static_cast to the same type.
  def test_a_c_style_cast_is_a_static_cast
    assert_includes port("love.data.newDataView").definition, "newDataView(data, static_cast<size_t>(offset.value), " \
      "static_cast<size_t>(value_or(size, data->getSize() - offset.value)))"
    assert_includes port("ParticleSystem:setBufferSize").definition,
      "t.setBufferSize(static_cast<love::uint32>(arg1.value));"
    assert_includes port("love.graphics.newParticleSystem").definition,
      "newParticleSystem(texture, static_cast<int>(value_or(size, W_NEWPARTICLESYSTEM_SIZE)))"
  end

  # w_RecordingDevice_start casts its channels to int twice
  # (wrap_RecordingDevice.cpp:45), and w_ParticleSystem_setBufferSize its
  # size, a double, to a lua_Number, which is one. clang-tidy's
  # readability-redundant-casting refuses a cast to the type a value has.
  def test_a_cast_to_the_type_a_value_has_is_left_out
    assert_includes port("RecordingDevice:start").definition,
      "channels = value_or(argument4, RecordingDevice::DEFAULT_CHANNELS);"
    assert_includes port("ParticleSystem:setBufferSize").definition, "if (arg1.value < 1.0 ||"
  end

  # w_vibrate reads its seconds with luaL_optnumber(L, 1, 0.5), and
  # clang-tidy's readability-magic-numbers refuses 0.5 in the binding, so
  # the port names it, while a default of 0 or 1 stays as it is.
  def test_a_magic_number_default_is_a_named_constant
    port = port("love.system.vibrate")

    assert_equal ["constexpr double W_VIBRATE_SECONDS = 0.5;"], port.default_constants
    assert_includes port.definition, "value_or(seconds, W_VIBRATE_SECONDS)"
    assert_empty port("love.event.pump").default_constants
  end

  # luax_checktouchid reads a touch's id from a light userdata, the
  # pointer LÖVE makes of SDL's finger id (wrap_Touch.cpp:36-42), which
  # Lota's event module gives Ruby as the Integer the pointer holds
  # (native/event.cpp, push_value). The port takes that Integer and turns
  # it back into LÖVE's int64 as LÖVE does, through intptr_t, so an id
  # read from an event finds its touch; the file includes <cstdint>.
  def test_a_touch_id_is_read_as_the_integer_its_pointer_holds
    port = port("love.touch.getPressure")

    assert_includes port.definition, "double w_getPressure(NumberOnly<std::uintptr_t> id)"
    assert_includes port.definition,
      "instance()->getTouch(static_cast<love::int64>(static_cast<std::intptr_t>(id.value)))"
    assert_includes port.registration, %(Rice::Arg("id"))
    assert_includes port.rbs, ": (Integer id) -> Float"
    list = Bindings::BindingList.new
    list.generate("love.touch.isMouse")
    assert_includes BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/touch.cpp"),
      "#include <cstdint>"
  end

  # w__optMipmap reads a mipmap for each size of a Texture and raises for
  # one it lacks (wrap_Texture.cpp:44-57), so the port has the helper's
  # statements where the wrap function calls it, and its result there.
  def test_a_helper_that_returns_a_value_is_written_out_where_it_is_called
    code = port("Texture:getWidth").definition

    assert_operator code.index(%(throw love::Exception("Invalid mipmap index: %d", mipmap + 1);)), :<,
      code.index("return t.getWidth(mipmap);")
    refute_includes code, "w__optMipmap"
  end

  # luax_checksensortype calls its result type and takes its argument's
  # position as i, and w_hasSensor passes it 1 and declares a type of its
  # own to hold the result (wrap_Sensor.cpp:32-48).
  def test_a_variable_that_holds_a_helpers_result_is_the_helpers_own
    code = port("love.sensor.hasSensor").definition

    assert_includes code, "bool w_hasSensor(const TextOrNumber &type)"
    assert_equal 1, code.scan("Sensor::SensorType type_value").size
    assert_includes code, %(raise_enum_error("sensor mode", Sensor::getConstants(type_value), type);)
  end

  # w_setBlendState calls luax_checkblendop and luax_checkblendfactor
  # nine times, and each call declares a str of its own.
  def test_a_helper_called_again_has_variables_of_its_own
    code = port("love.graphics.setBlendState").definition

    declared = code.scan(/const char \*const (\w+) =/).flatten

    assert_equal 9, declared.size
    assert_equal declared.uniq, declared
  end

  # luaL_argerror raises for an argument of the right type whose value
  # LÖVE can't use, as w_Decoder_seek does for a negative offset
  # (wrap_Decoder.cpp:100-101), which is an ArgumentError in Ruby.
  def test_an_argument_error_becomes_an_argument_error
    code = port("Decoder:seek").definition

    assert_includes code, %(if (offset.value < 0) {\nraise_argument_error("can't seek to a negative position");\n})
  end

  # w_ParticleSystem_getPosition and w_BezierCurve_getControlPoint copy a
  # Vector2 that the engine returns by const reference, and change neither.
  def test_a_local_the_engine_returns_by_reference_refers_to_it
    assert_includes port("ParticleSystem:getPosition").definition, "const love::Vector2 &pos = t.getPosition();"
    assert_includes port("BezierCurve:getControlPoint").definition,
      "const Vector2 &v = curve.getControlPoint(idx_value);"
  end

  # w_getFullscreen calls luaL_error without returning what it returns
  # (wrap_Window.cpp:340), which raises all the same.
  def test_an_error_raised_without_return_still_raises
    assert_includes port("love.window.getFullscreen").definition, %(throw love::Exception("Unknown fullscreen type.");)
  end

  # LÖVE fills a table with the names of a vector, by index, with
  # lua_rawseti in w_getOutputSpatializationFilters (wrap_Audio.cpp:564-576)
  # and with lua_rawset in w_getPlaybackDevices (lines 593-607), which
  # pushes the index first. The port returns an Array of them.
  def test_a_table_filled_in_a_loop_is_an_array
    %w[love.audio.getOutputSpatializationFilters love.audio.getPlaybackDevices].each do |name|
      port = port(name)

      assert_match(/for \(const auto &element : (?:filters|list)\) \{\nresults\.push\(element, false\);\n\}\nreturn results;/,
        port.definition)
      assert_includes port.rbs, "() -> Array[String]"
    end
  end

  # w_Joystick_getAxes pushes each axis and returns how many it pushed
  # (wrap_Joystick.cpp:127-136), which a game sees as several values, and
  # rule 4 makes an Array.
  def test_a_value_pushed_for_each_element_is_in_an_array
    port = port("Joystick:getAxes")

    assert_includes port.definition, "Rice::Array results = ruby::array_with_room(axes.size());"
    assert_includes port.definition, "for (const float value : axes) {\nresults.push(static_cast<double>(value), false);"
    assert_includes port.rbs, "() -> Array[Float]"
  end

  # w_BezierCurve_render puts a point's x and y one after the other in one
  # table with room for both (wrap_BezierCurve.cpp:182-189).
  def test_a_loop_that_stores_two_values_adds_both
    code = port("BezierCurve:render").definition

    assert_includes code, "ruby::array_with_room(points.size() * 2)"
    assert_includes code, "results.push(static_cast<double>(element.x), false);\nresults.push(static_cast<double>(element.y), false);"
  end

  # w_getStats sets each field of one table (wrap_Graphics.cpp:3227-3264).
  def test_a_table_with_named_fields_is_a_hash
    port = port("love.graphics.getStats", assume: { "lua_istable(L, 1)" => false })

    assert_includes port.definition, "Rice::Hash w_getStats()"
    assert_includes port.definition, "ruby::set_field(fields, \"drawcalls\", stats.drawCalls);"
    assert port.definition.end_with?("return fields;\n}\n")
    assert_match(/-> \{ drawcalls: Integer, .*, buffermemory: Integer \}\z/, port.rbs)
  end

  # w_Buffer_getFormat stores each member's table with lua_rawseti, and
  # reads the member's own fields from a struct inside it
  # (wrap_Buffer.cpp:384-421).
  def test_a_list_of_tables_with_named_fields_is_an_array_of_arrays
    port = port("Buffer:getFormat")

    assert_includes port.definition, "for (const auto &member : members) {\n" \
      "constexpr std::size_t field_count = 6;\nRice::Array fields = ruby::array_with_room(field_count);\n" \
      "fields.push(member.decl.name, false);"
    assert_includes port.definition, "fields.push(std::string(formatstr), false);"
    assert_includes port.definition, "results.push(fields, false);\n}\nreturn results;"
    assert_includes port.rbs, "() -> Array[[String, String, Integer, Integer, Integer, Integer]]"
  end

  # w_getFullscreenModes pushes each table's index before it, for
  # lua_settable (wrap_Window.cpp:287-306).
  def test_the_index_of_a_table_in_a_list_is_left_out
    code = port("love.window.getFullscreenModes").definition

    assert_includes code, "Rice::Array fields = ruby::array_with_room(field_count);\nfields.push(element.width, false);"
  end

  # w_getJoysticks asks the engine for each Joystick by its index
  # (wrap_JoystickModule.cpp:36-49), so the port keeps the index.
  def test_a_loop_over_a_count_keeps_its_index
    code = port("love.joystick.getJoysticks").definition

    assert_includes code, "ruby::array_with_room(static_cast<std::size_t>(stickcount))"
    assert_includes code, "for (int i = 0; i < stickcount; i++) {"
  end

  # w_newCubeFaces holds each face in a StrongRef, which luax_pushtype takes
  # as it is (wrap_Image.cpp:131-139) and an Array doesn't.
  def test_an_object_in_a_strong_reference_is_added_by_its_pointer
    port = port("love.image.newCubeFaces")

    assert_includes port.definition, "for (const auto &face : faces) {\nresults.push(face.get(), false);"
    assert_includes port.rbs, "-> Array[ImageData]"
  end

  # Joystick:hasSensor calls luax_enumerror without returning what it
  # returns (wrap_Joystick.cpp:390-391), which raises all the same, so the
  # port raises there too.
  def test_an_enum_error_raised_without_return_still_raises
    code = port("Joystick:hasSensor").definition

    assert_includes code, %(raise_enum_error("sensor type", Sensor::getConstants(type_value), type);)
    refute_match(/luax_/, code)
  end

  # w_getIndex passes the Joystick it is called on to
  # JoystickModule::getIndex, which takes a pointer, and the port takes
  # the Joystick by reference, so it passes its address.
  def test_the_object_a_method_is_called_on_is_passed_by_its_address
    assert_includes port("Joystick:getConnectedIndex").definition, "instance()->getIndex(&j)"
  end

  # love.joystick registers Joystick, a class with its own module's name,
  # and has functions of its own, so the class lives under the module.
  def test_a_class_named_for_its_module_lives_under_it_beside_the_modules_functions
    list = Bindings::BindingList.new
    list.generate("love.joystick.getJoystickCount")
    list.generate("Joystick:getName")
    files = BindingsHelper.generator(list:).files

    assert_includes files.fetch("ext/lota/native/generated/joystick.cpp"),
      %(Rice::define_class_under<Joystick>(Rice::define_module_under(native, "Joystick"), "Joystick"))
    assert_includes files.fetch("sig/_internal/lota/native/generated.rbs"), "    module Joystick\n      class Joystick\n"
  end

  # The generated file includes a header for each name it uses: the class
  # of an object argument (w_setFont's Font), std::min and std::max,
  # LÖVE's integer limits, and its Rect (w_getSafeArea's, common/math.h), as clang-tidy's misc-include-cleaner requires.
  def test_a_module_file_includes_what_its_ports_use
    list = Bindings::BindingList.new
    list.generate("love.graphics.setFont")
    list.generate("love.graphics.setDefaultFilter")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics.cpp")

    assert_includes code, %(#include "graphics/Font.h")
    assert_includes code, %(#include "common/int.h")
    assert_includes code, "#include <algorithm>"
    safe_area = Bindings::BindingList.new
    safe_area.generate("love.window.getSafeArea")
    assert_includes BindingsHelper.generator(list: safe_area).files.fetch("ext/lota/native/generated/window.cpp"),
      %(#include "common/math.h")
  end

  # One file for all of love.graphics or love.physics took over 30
  # seconds to compile on Windows, and a change to it has to be built and
  # checked within 60, so their bindings are written in parts, by the wrap
  # file each is ported from.
  def test_a_large_modules_bindings_are_written_in_parts_by_wrap_file
    list = Bindings::BindingList.new
    [
      "love.graphics.reset",
      "ParticleSystem:getCount",
      "Font:getHeight",
      "love.physics.getMeter",
      "Body:getX",
      "RevoluteJoint:getJointAngle",
      "Contact:getFriction",
    ].each { |name| list.generate(name) }
    files = BindingsHelper.generator(list:).files

    {
      "graphics" => "w_reset",
      "graphics_particle_system" => "w_ParticleSystem_getCount",
      "graphics_objects" => "w_Font_getHeight",
      "physics" => "w_Contact_getFriction",
      "physics_body" => "w_Body_getX",
      "physics_joints" => "w_RevoluteJoint_getJointAngle",
    }.each do |part, function|
      code = files.fetch("ext/lota/native/generated/#{part}.cpp")
      assert_includes code, "#{function}(", part
      assert_includes code, "void define_generated_#{part}(const Rice::Module &native)"
      assert_includes files.fetch("ext/lota/native/generated/bindings.hpp"), "define_generated_#{part}(native);"
      assert_includes files.fetch("ext/lota/native/generated/sources.cmake"), "generated/#{part}.cpp"
    end
    assert_includes files.fetch("ext/lota/native/generated/graphics_objects.cpp"),
      %(constexpr const char *MODULE = "Lota::Graphics";)
  end

  # w_Texture_setDepthSampleMode gives a sampler state's depthSampleMode to
  # getConstant (wrap_Texture.cpp), which graphics/renderstate.h declares
  # for CompareMode, a type the port never names.
  def test_a_depth_sample_mode_has_the_header_of_its_getconstant
    list = Bindings::BindingList.new
    list.generate("Texture:setDepthSampleMode")

    assert_includes BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics_objects.cpp"),
      %(#include "graphics/renderstate.h")
  end

  # wrap_Decoder.cpp defines LÖVE's instance() macro for love.sound's
  # class, Sound, but Decoder:getSampleRate never reaches it, so the file
  # does not include Sound.h, which clang-tidy's misc-include-cleaner would
  # refuse; Data's class is LÖVE's common Data (common/Data.h), and the
  # size_t its size is, <cstddef>'s.
  def test_a_module_file_includes_its_modules_class_only_when_it_reaches_the_module
    list = Bindings::BindingList.new
    list.generate("Decoder:getSampleRate")
    sound = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/sound.cpp")
    data = Bindings::BindingList.new
    data.generate("Data:getSize")

    assert_includes sound, %(#include "sound/Decoder.h")
    refute_includes sound, %(#include "sound/Sound.h")
    data_file = BindingsHelper.generator(list: data).files.fetch("ext/lota/native/generated/data.cpp")
    assert_includes data_file, %(#include "common/Data.h")
    assert_includes data_file, "#include <cstddef>"
  end

  # love.math's class, Math, is declared in MathModule.h, as no Math.h
  # exists; a header is found by the class it declares, not by a name that
  # matches only on a file system that ignores case (common/math.h).
  def test_a_module_class_is_included_from_the_header_that_declares_it
    list = Bindings::BindingList.new
    list.generate("love.math.newTransform")
    math = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/math.cpp")

    assert_includes math, %(#include "math/MathModule.h")
    refute_includes math, %(#include "common/math.h")
  end

  # w_SoundData_copyFrom reads its source as a const SoundData *, which the
  # port takes as LÖVE declares it.
  def test_an_object_read_as_const_is_taken_const
    assert_includes port("SoundData:copyFrom").definition,
      "void w_SoundData_copyFrom(SoundData &dst, const SoundData *src, " \
        "NumberOrText<int> src_start, NumberOrText<int> count, std::optional<NumberOrText<int>> dst_start)"
  end

  # w_Transform_inverseOf reads its source as a Transform * but calls only
  # its const getMatrix, as clang-tidy's misc-const-correctness sees, so
  # the port takes it const; w_Transform_apply passes its other Transform
  # on to Transform::apply, which takes it as it is.
  def test_an_object_only_const_methods_reach_is_taken_const
    assert_includes port("Transform:inverseOf").definition, "const Transform *source)"
    assert_includes port("Transform:apply").definition, "(Transform &t, Transform *other)"
  end

  # w_Source_setPitch limits its pitch by std::numeric_limits<lua_Number>,
  # Lua's number, a double in LÖVE's LuaJIT, so the port limits it by a
  # double's and its file includes <limits>.
  def test_lua_numbers_limits_become_a_doubles
    list = Bindings::BindingList.new
    list.generate("Source:setPitch")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/audio.cpp")

    assert_includes code, "std::numeric_limits<double>::max()"
    refute_includes code, "lua_Number"
    assert_includes code, "<= 0.0F"
    assert_includes code, "#include <limits>"
  end

  # w_ParticleSystem_getCount pushes the uint32 ParticleSystem::getCount
  # returns, which the port returns as love::uint32, as it casts to one,
  # because clang-tidy's misc-include-cleaner finds common/int.h only so.
  def test_an_integer_the_engine_names_in_full_is_returned_as_loves_type
    port = port("ParticleSystem:getCount")

    assert_includes port.definition, "love::uint32 w_ParticleSystem_getCount(const ParticleSystem &t) {"
    assert_match(/-> Integer\z/, port.rbs)
  end

  # w_GlyphData_getGlyph declares a uint32, which Box2D's global uint32
  # would answer for, and w_GlyphData_getFormat names the pixel format
  # only through GlyphData::getFormat's return type (wrap_GlyphData.cpp:
  # 64-70 and 115-125), so the local is love::uint32 and the file includes
  # common/pixelformat.h for its getConstant.
  def test_love_integer_locals_are_qualified_and_a_pixel_format_lookup_has_its_header
    list = Bindings::BindingList.new
    list.generate("GlyphData:getGlyph")
    list.generate("GlyphData:getFormat")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/font.cpp")

    assert_includes code, "const love::uint32 glyph = t.getGlyph();"
    assert_includes code, '#include "common/pixelformat.h"'
    refute_includes BindingsHelper.generator(list: Bindings::BindingList.new.tap { |only| only.generate("GlyphData:getGlyph") })
      .files.fetch("ext/lota/native/generated/font.cpp"), "pixelformat.h"
  end

  # w_readbackBuffer reads its byte offset as a lua_Integer, a type of Lua's
  # that the extension does not have, so the port reads a long long, which
  # lua_Integer is.
  def test_a_lua_integer_is_a_long_long
    list = Bindings::BindingList.new
    list.generate("love.graphics.readbackBuffer")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics.cpp")

    assert_includes code, "NumberOrText<long long>> offset"
    refute_includes code, "lua_Integer"
  end

  # w_ParticleSystem_getEmissionArea declares a love::Vector2, so its file
  # includes the header of that name.
  def test_a_vector_declared_in_a_port_has_its_header_included
    list = Bindings::BindingList.new
    list.generate("ParticleSystem:getEmissionArea")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics_particle_system.cpp")

    assert_includes code, "love::Vector2 p{};"
    assert_includes code, '#include "common/Vector.h"'
  end

  # w_Buffer_clear reads its offset and size into a lua_Number, hoisted into
  # a local of its own; the local is a double, as every lua_Number is, and
  # so is what it reads, which no cast needs to make one.
  def test_a_hoisted_lua_number_is_a_double
    list = Bindings::BindingList.new
    list.generate("Buffer:clear")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics_objects.cpp")

    assert_includes code, %(const double offsetp_value = required(offsetp, "offsetp").value;)
    refute_includes code, "lua_Number"
  end

  # w_setFused takes any value and asks whether it is truthy
  # (luax_toboolean), which Rice reads as a bool.
  def test_a_truthy_argument_is_a_bool
    port = port("love.filesystem.setFused")

    assert_includes port.definition, "void w_setFused(bool fused)"
    assert_includes port.rbs, "(bool fused) -> nil"
  end

  # w_setVisible reads its flag with luax_checkboolean, which raises for
  # anything but true or false, nil included (src/common/runtime.cpp:
  # 259-263), where Rice would fill a bool by Ruby's truth. So the port
  # takes the value as given and checks it where LÖVE reads it.
  def test_a_checked_boolean_is_checked_where_lovee_reads_it
    port = port("love.mouse.setVisible")

    assert_includes port.definition, "void w_setVisible(BooleanArgument b) {\nconst bool b_value = check_boolean(b);\n" \
      "instance()->setVisible(b_value);"
    assert_includes port.registration, %(Rice::Arg("b"))
    assert_includes port.rbs, "(bool b) -> nil"
  end

  # w_newWorld reads whether bodies may sleep with luax_optboolean(L, 3,
  # true), which takes true for anything but true or false, nil and a
  # left-out argument included (src/common/runtime.cpp:270-275). So Rice
  # passes the value as given, nil when left out, and the port takes
  # LÖVE's default where LÖVE does.
  def test_an_optional_boolean_takes_its_default_for_anything_but_true_or_false
    port = port("love.physics.newWorld")

    assert_match(/std::optional<NumberOrText<double>> gy,\s+BooleanArgument sleep\)/, port.definition)
    assert_includes port.definition, "opt_boolean(sleep, true)"
    assert_includes port.registration, %(Rice::Arg("sleep") = BooleanArgument())
    assert_match(/\?bool\? sleep\) -> World\z/, port.rbs)
  end

  # w_setClipboardText reads a const char *, which the port's std::string
  # parameter stands for; System::setClipboardText takes a std::string, so
  # the parameter passes as it is, while a method that takes a const char *
  # still gets c_str().
  def test_a_string_parameter_passes_as_it_is_where_the_engine_takes_a_string
    assert_includes port("love.system.setClipboardText").definition, "instance()->setClipboardText(text);"
    assert_includes port("love.graphics.setLineStyle").definition, "getConstant(style.c_str(), style_value)"
  end

  def test_a_runtime_test_of_an_argument_makes_it_optional
    port = port("love.graphics.circle")

    assert_includes port.definition, "std::optional<NumberOrText<int>> points"
    assert_includes port.definition, "if (!points.has_value())"
    assert_includes port.registration, %(Rice::Arg("points") = std::optional<NumberOrText<int>>())
    assert_equal "def native: (text_or_number mode, number_or_text x, number_or_text y, " \
      "number_or_text radius, ?number_or_text? points) -> nil", port.rbs.sub("self.", "")
  end

  # w_setTextInput reads x, y, w, and h with checks, in four statements,
  # so a missing one is the first LÖVE names. C++ leaves the order of a
  # call's arguments unspecified, and GCC on x86_64 evaluates them right
  # to left, so each checked read is a local of its own, declared where
  # LÖVE reads it, rather than inlined into the call.
  def test_a_checked_read_is_read_where_lovee_reads_it
    code = port("love.keyboard.setTextInput").definition
    reads = %w[x y w h].map { |name| code.index(%(const double #{name}_value = required(#{name}, "#{name}").value;)) }

    assert_equal 4, reads.compact.size, code
    assert_equal reads.sort, reads
    assert_operator reads.last, :<, code.index("instance()->setTextInput(enable_value, x_value, y_value, w_value, h_value);")
  end

  # w_SpriteBatch_setDrawRange reads its start, which Lua counts from 1,
  # into a variable as (int) luaL_checkinteger(L, 2) - 1, and the engine
  # counts from 0, so the port keeps the subtraction the declaration
  # makes, as w_Quad_setLayer's does.
  def test_a_variable_read_with_arithmetic_keeps_it
    assert_includes port("SpriteBatch:setDrawRange").definition, %(const int start_value = (required(start, "start").value - 1);)
    assert_includes port("Quad:setLayer").definition, "quad.setLayer((layer.value - 1));"
  end

  # w_Quad_setViewport reads the texture's height (argument 7) only when
  # it is given a width (argument 6), so Ruby may leave both out: an
  # argument after an optional one is optional too, as a Ruby method's
  # positional parameters are, and a form that reads it says so when it is
  # missing, naming it as Rice names a missing argument.
  def test_an_argument_after_an_optional_one_is_optional_and_required_where_read
    port = port("Quad:setViewport")

    assert_includes port.registration, %(Rice::Arg("sw") = std::optional<NumberOrText<double>>(), ) +
      %(Rice::Arg("sh") = std::optional<NumberOrText<double>>())
    assert_includes port.definition, %(const double sw_value = required(sw, "sw").value;\nconst double sh_value = required(sh, "sh").value;\n) +
      "quad.refresh(v, sw_value, sh_value);"
    assert_match(/\?number_or_text\? sw, \?number_or_text\? sh\) -> nil\z/, port.rbs)
  end

  def test_arguments_beyond_the_bound_form_are_pruned
    code = port("love.graphics.rectangle", arguments: 5).definition

    refute_includes code, "rx"
    assert_includes code, "instance()->rectangle(mode_value, static_cast<float>(x.value), " \
      "static_cast<float>(y.value), static_cast<float>(w.value), static_cast<float>(h.value))"
  end

  def test_an_assumed_condition_picks_the_form
    code = port("love.graphics.setColor", arguments: 4, assume: { "lua_istable(L, 1)" => false }).definition

    assert_includes code, "Colorf c(static_cast<float>(r.value),"
    refute_includes code, "rawgeti"
  end

  # luaL_optnumber takes its default for nil as for an argument left out, so
  # the port takes an empty std::optional for both, and LÖVE's default.
  def test_an_optional_reader_takes_its_default_for_nil
    port = port("love.event.pump")

    assert_includes port.definition, "std::optional<NumberOrText<double>> wait_timeout"
    assert_includes port.definition, "value_or(wait_timeout, 0.0F)"
    assert_includes port.registration, %(Rice::Arg("wait_timeout") = std::optional<NumberOrText<double>>())
    assert_match(/\?number_or_text\? wait_timeout\)/, port.rbs)
  end

  # w_BezierCurve_insertControlPoint counts the index it read down, so the
  # port reads it into a local it can change.
  def test_a_variable_loves_code_changes_is_a_local
    port = port("BezierCurve:insertControlPoint")

    assert_includes port.definition, "int idx_value = value_or(idx, -1);"
    assert_includes port.definition, "idx_value--;"
  end

  # Rule 14: a float result is widened to a Float, an int stays an Integer.
  def test_results_take_the_type_lovees_cpp_holds_them_in
    assert_includes port("love.graphics.getLineWidth").definition,
      "double w_getLineWidth() {\nreturn static_cast<double>(instance()->getLineWidth());"
    assert_includes port("love.graphics.getWidth").definition, "int w_getWidth() {"
    assert_match(/-> \[Float, Float, Float, Float\]\z/, port("love.graphics.getColor").rbs)
  end

  # w_Data_getSize pushes the size_t Data::getSize returns as a lua_Number,
  # which rule 14 makes an Integer, as the C++ holds it: the port returns
  # it as the size_t it is, without the cast to a Lua number.
  def test_an_integer_pushed_as_a_lua_number_stays_an_integer
    port = port("Data:getSize")

    assert_includes port.definition, "size_t w_Data_getSize(const Data &t) {\nreturn t.getSize();\n}"
    assert_match(/-> Integer\z/, port.rbs)
  end

  # w_getX declares two doubles in one statement (double x, y;), which
  # getPosition fills; the port declares each in a statement of its own,
  # initialized, and pushes x as the Float LÖVE holds it in.
  def test_variables_declared_together_are_declared_apart
    port = port("love.mouse.getX")

    assert_includes port.definition, "double w_getX() {\ndouble x{};\ndouble y{};\n" \
      "instance()->getPosition(x, y);\nreturn x;"
    assert_equal "def native: () -> Float", port.rbs.sub("self.", "")
  end

  def test_a_method_takes_its_object_const_when_it_only_reads_it
    code = port("Texture:isCanvas", main_thread: "Lota::Graphics").definition

    assert_includes code, "bool w_Texture_isCanvas(const Texture &t)"
    assert_includes code, "require_main_thread(MODULE);"
    assert_includes port("RandomGenerator:setState").definition, "(RandomGenerator &rng, const TextOrNumber &statestr)"
  end

  # Rule 4: w_SpriteBatch_getDrawRange returns nothing when the batch
  # draws every sprite and two values otherwise, so the port returns an
  # Array on both paths, empty on the first
  # (doc/contributors/design/translation.md).
  def test_a_form_that_returns_several_values_returns_an_array_on_every_path
    port = port("SpriteBatch:getDrawRange", main_thread: "Lota::Graphics")

    assert_includes port.definition, "Rice::Array w_SpriteBatch_getDrawRange(const SpriteBatch &t) {\n" \
      "require_main_thread(MODULE);\nconstexpr long most_results = 2;\nRice::Array results(rb_ary_new_capa(most_results));"
    assert_includes port.definition, "if (!t.getDrawRange(start, count)) {\nreturn results;\n}"
    assert_includes port.definition, "results.push(start + 1, false);\nresults.push(count, false);\nreturn results;"
    assert_match(/-> Array\[Integer\]\z/, port.rbs)
  end

  # The Array of a form that returns several values is made with room for
  # the most it returns, so Ruby holds them inside the Array's own slot.
  # Pushed one at a time into an empty Array, a fourth value outgrows the
  # slot and moves them all to a buffer from malloc, which Ruby 4.1 counts
  # toward a major collection (oldmalloc), so a game that reads a color
  # each frame ran major collections it otherwise would not.
  def test_a_form_that_returns_several_values_makes_its_array_with_room_for_them
    port = port("love.graphics.getColor")

    assert_includes port.definition, "Rice::Array w_getColor() {\nconstexpr long most_results = 4;\nRice::Array results(rb_ary_new_capa(most_results));"
    assert_equal 4, port.definition.scan("results.push(").size
  end

  # clang-tidy takes any number above four in Lota's C++ for a magic
  # number, so the count is a named constant even where it is five.
  def test_the_most_values_a_form_returns_is_a_named_constant
    port = port("love.graphics.getStencilState", main_thread: "Lota::Graphics")

    assert_includes port.definition, "constexpr long most_results = 5;\nRice::Array results(rb_ary_new_capa(most_results));"
  end

  # Rule 4 again: w_File_tell returns luax_ioError's nil and message when
  # the position is unknown, and the position otherwise, so both are an
  # Array, and the message is the one LÖVE formats. The position is the
  # Integer its int64 holds (rule 14), though LÖVE pushes it as a
  # lua_Number. Each else follows an if that returns, so what it holds
  # follows the if instead, as clang-tidy's readability-else-after-return
  # asks.
  def test_an_io_error_returns_nil_and_its_message_in_an_array
    port = port("File:tell")

    assert_includes port.definition, "Rice::Array w_File_tell(File &file) {\nconstexpr long most_results = 2;\nRice::Array results(rb_ary_new_capa(most_results));"
    assert_includes port.definition, %(if (pos == -1) {\nreturn io_error("Invalid position.");\n})
    assert_match(/\}\nresults\.push\(pos, false\);\nreturn results;\n\}\n\z/, port.definition)
    refute_includes port.definition, "else"
    assert_match(/-> Array\[Integer \| nil \| String\]\z/, port.rbs)
  end

  # w_File_open catches the engine's exception around the call that can
  # throw it and returns luax_ioError's nil and message from the catch
  # (wrap_File.cpp:84-91), so the port keeps the try and its catch, and
  # both paths return an Array (rule 4).
  # w_setPlaybackDevice reads its device with luaL_optstring(L, 1,
  # nullptr), so a device left out is a null pointer, which no
  # std::string holds: the port passes the given name's characters, or
  # nullptr, and its two results on failure are an Array (rule 4).
  def test_an_optional_string_that_defaults_to_null_is_a_null_pointer
    port = port("love.audio.setPlaybackDevice")

    assert_includes port.definition, "instance()->setPlaybackDevice(device.has_value() ? device->c_str() : nullptr);"
    refute_includes port.definition, "value_or(nullptr)"
    assert_match(/-> Array\[bool \| String\]\z/, port.rbs)
  end

  def test_a_try_block_and_its_catch_are_ported
    port = port("File:open")

    assert_includes port.definition, "Rice::Array w_File_open(File &file, const TextOrNumber &mode) {\nconstexpr long most_results = 2;\nRice::Array results(rb_ary_new_capa(most_results));"
    assert_includes port.definition, "try {\nresults.push(file.open(mode_value), false);\n}\n" \
      "catch (love::Exception &e) {\nreturn io_error(\"%s\", e.what());\n}\nreturn results;\n}"
    assert_match(/-> Array\[bool \| nil \| String\]\z/, port.rbs)
  end

  # w_Source_clone pushes the Source it made and releases its own
  # reference, so the port returns the pointer, keeps the release out,
  # and has Rice give that reference to the Ruby wrapper
  # (Return().takeOwnership(), native/binding.hpp). w_SpriteBatch_getTexture
  # pushes a Texture the batch keeps, so the wrapper retains its own.
  def test_a_pushed_engine_object_is_returned_and_one_the_wrap_function_releases_is_owned
    clone = port("Source:clone")
    texture = port("SpriteBatch:getTexture", main_thread: "Lota::Graphics")

    assert_includes clone.definition, "Source * w_Source_clone(Source &t) {\nSource *clone = nullptr;\n" \
      "clone = t.clone();\nreturn clone;\n}"
    assert_includes clone.registration, "Rice::Return().takeOwnership()"
    assert_equal "def native: () -> Source", clone.rbs
    refute_includes texture.registration, "takeOwnership"
    assert_includes texture.definition, "return t.getTexture();"
    assert_equal "def native: () -> Texture", texture.rbs
  end

  # w_openFile pushes the File it made among results it may push in place
  # of it (luax_ioError), and releases its own reference
  # (wrap_Filesystem.cpp:230-252), so the File's wrapper adopts that
  # reference as it goes into the results: Rice::Array#push would retain
  # it, and the File would never be closed.
  def test_an_owned_engine_object_among_several_results_is_adopted
    open_file = port("love.filesystem.openFile")

    assert_includes open_file.definition, "results.push(Rice::Object(Rice::detail::wrap_engine_object(t, true)), false);"
  end

  # w_Video_getSource declares its Source auto (wrap_Video.cpp:45-54),
  # which clang-tidy's readability-qualified-auto has say it is a
  # pointer, and misc-const-correctness a const one to const, as it only
  # tests it, for truth, which readability-implicit-bool-conversion has
  # compare with nullptr.
  def test_an_auto_that_holds_a_pointer_says_so_and_is_compared_with_null
    port = port("Video:getSource")

    assert_includes port.definition, "const auto *const source = video.getSource();\nif (source != nullptr) {\n"
    assert_equal "def native: () -> Source?", port.rbs
  end

  # luax_pushshape pushes a Shape as the class its type names
  # (wrap_Shape.cpp:36-63), as Rice wraps a pointer, so it is a push of the
  # Shape; and w_Body_getShape pushes nil when there is none.
  def test_a_shape_is_pushed_as_an_object_and_nil_as_a_null_pointer
    port = port("Body:getShape")

    assert_includes port.definition, "Shape *s = t.getShape();\nif (s != nullptr) {\nreturn s;\n}\nreturn nullptr;\n}"
    assert_equal "def native: () -> Shape?", port.rbs
    assert_equal "def native: () -> [Shape, Shape]", port("Contact:getShapes").rbs
  end

  # w_Transform_translate pushes its own Transform back for Lua's
  # chaining (lua_pushvalue(L, 1)), which the Ruby wrapper does by
  # returning itself, so the port returns nothing.
  def test_a_method_that_pushes_its_own_object_returns_nothing
    port = port("Transform:translate")

    assert_includes port.definition, "void w_Transform_translate(Transform &t, NumberOrText<double> x, NumberOrText<double> y) {\n" \
      "t.translate(static_cast<float>(x.value), static_cast<float>(y.value));\n}"
    assert_equal "def native: (number_or_text x, number_or_text y) -> nil", port.rbs
  end

  # w_Shape_getBody returns no value when the Shape has no Body, which a
  # Lua caller reads as nil, so the port returns nil there.
  def test_a_form_that_returns_one_object_or_none_returns_nil_for_none
    port = port("Shape:getBody")

    assert_includes port.definition, "if (body == nullptr) {\nreturn nullptr;\n}\nreturn body;"
    assert_equal "def native: () -> Body?", port.rbs
  end

  # w_SoundData_slice declares its SoundData and the slice in one
  # statement, and w_getDesktopDimensions its width and height with their
  # initializers; the port declares each apart, with its own.
  def test_variables_declared_together_with_initializers_are_declared_apart
    assert_includes port("SoundData:slice").definition, "SoundData *c = nullptr;\nc = t.slice(start.value, value_or(length, -1));"
    assert_includes port("love.window.getDesktopDimensions", main_thread: "Lota::Window").definition,
      "int width = 0;\nint height = 0;\n"
  end

  # luax_checkgraphicscreated (wrap_Graphics.cpp:56-61) raises unless the
  # graphics module has a window; the port makes its check where the wrap
  # function calls it.
  def test_a_guard_helper_is_checked_where_it_is_called
    assert_includes port("love.graphics.getFont").definition,
      %(if (!instance()->isCreated()) {\nthrow love::Exception("love.graphics cannot function without a window.");\n})
  end

  # w_newSpriteBatch reads its usage only when it has more than two
  # arguments, which in Ruby is when the third is given.
  def test_a_count_of_the_arguments_tests_whether_one_is_given
    code = port("love.graphics.newSpriteBatch").definition

    assert_includes code, "if (usage.has_value()) {"
    assert_includes code, "BufferDataUsage usage_value = BUFFERDATAUSAGE_DYNAMIC;"
    refute_includes code, "lua_gettop"
  end

  # w_setColorMask sets every channel from one boolean when it has at
  # most one argument, and w_setStencilState resets the state when it has
  # at most one and that one is nil, which in Ruby is when the second is
  # not given. A form that reads an argument such a test made optional,
  # with a check where no test guards it, requires it, as LÖVE's check
  # raises without it.
  def test_a_count_of_at_most_some_arguments_tests_whether_the_next_is_left_out
    mask = port("love.graphics.setColorMask").definition
    stencil = port("love.graphics.setStencilState").definition

    assert_includes mask, "if (!g.has_value()) {"
    refute_includes mask, "lua_gettop"
    assert_match(/if \(!comparestr\.has_value\(\) &&\s*!actionstr\.has_value\(\)\) \{/, stencil)
    assert_includes stencil, %(const char *const comparestr_value = required(comparestr, "comparestr").c_str();\n) +
      "if (!getConstant(comparestr_value, s.compare)) {"
    assert_includes stencil, "s.readMask = static_cast<love::uint32>(value_or(read_mask, LOVE_UINT32_MAX));"
  end

  # w_setDepthMode reads the compare mode's name and the write flag
  # before it checks the name, so a missing flag, or one that is not true
  # or false, is reported before an unknown name, as in LÖVE, which
  # inlining the flag into the call after the check would reverse.
  def test_a_checked_read_comes_before_the_statements_lovee_puts_after_it
    code = port("love.graphics.setDepthMode").definition
    order = [
      %(const bool write_value = check_boolean(required(write, "write"));),
      "if (!getConstant(str_value, compare_value))",
      "instance()->setDepthMode(compare_value, write_value);",
].map { |line| code.index(line) }

    assert_equal 3, order.compact.size, code
    assert_equal order.sort, order
  end

  # The render state's enums and structs (graphics/renderstate.h) and the
  # vertex enums (graphics/vertex.h) are declared outside any class, with
  # the getConstant overloads that read their names, so a file whose
  # ports name them includes those headers, as clang-tidy's
  # misc-include-cleaner asks, and a file whose ports name none does not.
  def test_a_module_file_includes_the_headers_of_the_enums_it_names
    list = Bindings::BindingList.new
    list.generate("love.graphics.setBlendMode")
    list.generate("love.graphics.setMeshCullMode")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics.cpp")
    plain = Bindings::BindingList.new
    plain.generate("love.graphics.setLineStyle")

    assert_includes code, %(#include "graphics/renderstate.h")
    assert_includes code, %(#include "graphics/vertex.h")
    refute_includes BindingsHelper.generator(list: plain).files.fetch("ext/lota/native/generated/graphics.cpp"),
      "graphics/renderstate.h"
  end

  # w_newBody tests its type's const char * for truth, and makes it 0
  # where it has none, as w_getSystemCursor starts its Cursor at 0; the
  # port compares the pointer with nullptr and starts it there, as
  # clang-tidy's readability-implicit-bool-conversion and
  # modernize-use-nullptr ask.
  # w_Video_setSource declares the Source it checks auto
  # (graphics/wrap_Video.cpp:56-67).
  def test_an_auto_that_holds_a_checked_object_says_it_is_a_pointer
    assert_includes port("Video:_setSource").definition, "auto *const source_value = required(source, \"source\");"
  end

  def test_a_pointer_tested_for_truth_is_compared_with_nullptr
    code = port("love.physics.newBody").definition

    assert_includes code, "? nullptr : argument4.value().c_str();"
    assert_includes code, "if (typestr != nullptr && !Body::getConstant(typestr, btype)) {"
    assert_includes port("love.mouse.getSystemCursor").definition, "Cursor *cursor = nullptr;"
  end

  # Rule 4 returns several values as an Array; where every path returns
  # the same ones, its type says which (w_getDesktopDimensions' width and
  # height), and where they differ, as w_SpriteBatch_getDrawRange's do, any
  # of them.
  def test_several_values_every_path_returns_are_a_tuple
    assert_match(/-> \[Integer, Integer\]\z/, port("love.window.getDesktopDimensions", main_thread: "Lota::Window").rbs)
    assert_match(/-> Array\[Integer\]\z/, port("SpriteBatch:getDrawRange", main_thread: "Lota::Graphics").rbs)
  end

  # A string LÖVE holds as a const char * returns as a std::string, alone
  # or among several values, so Rice gives Ruby the same String either way.
  def test_a_c_string_among_several_values_is_pushed_as_a_std_string
    assert_includes port("love.graphics.getDefaultFilter").definition, "results.push(std::string(minstr), false);"
  end

  # Rule 14: w_getMeter pushes the float meter as a Lua integer, which
  # truncates it, so the port returns it as an Integer; a one-byte integer,
  # SamplerState's maxAnisotropy, returns as the int it widens to rather
  # than the character Rice would make of it; and a method's result with a
  # number added (quad->getLayer() + 1) keeps the method's type.
  def test_numbers_take_the_type_the_push_gives_them
    assert_includes port("love.physics.getMeter").definition,
      "long long w_getMeter() {\nreturn static_cast<long long>(Physics::getMeter());\n}"
    assert_includes port("love.graphics.getDefaultFilter").definition, "results.push(static_cast<int>(s.maxAnisotropy), false);"
    assert_equal "def native: () -> [String, String, Integer]", port("love.graphics.getDefaultFilter").rbs.sub("self.", "")
    assert_includes port("Quad:getLayer").definition, "int w_Quad_getLayer(const Quad &quad) {\nreturn quad.getLayer() + 1;"
  end

  # w_Body_getKinematicState pushes the fields of two b2Vec2s, a struct
  # Box2D declares with its export macro (struct B2_API b2Vec2,
  # b2_math.h:42), whose floats the port reads as LÖVE's own classes'.
  def test_a_field_of_a_struct_declared_with_an_export_macro_has_its_type
    code = port("Body:getKinematicState").definition

    assert_includes code, "results.push(static_cast<double>(pos_o.x), false);"
    assert_includes code, "results.push(static_cast<double>(da_o), false);"
    assert_match(/-> \[Float, Float, Float, Float, Float, Float\]\z/, port("Body:getKinematicState").rbs)
  end

  # w_computeLinearStiffness reads its second Body only when one is given
  # (wrap_Physics.cpp:805-808), so luax_checkbody's check of it is made
  # only then, and never reaches into an empty optional.
  def test_an_object_read_only_when_given_is_checked_only_when_given
    list = Bindings::BindingList.new
    list.generate("love.physics.computeLinearStiffness")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/physics.cpp")

    assert_includes code, "if (argument4.has_value() && argument4.value()->body == nullptr) {"
    assert_includes code, "if (body1->body == nullptr) {"
  end

  # Box2D's types are named in the headers that declare them with its
  # export macro, as clang-tidy's misc-include-cleaner asks: b2Body in
  # b2_body.h, b2Vec2 in b2_math.h. A Body read only for its methods and
  # its fields' values is const, as clang-tidy's misc-const-correctness
  # asks of w_computeLinearStiffness's first.
  def test_box2d_types_take_their_headers_and_a_body_read_only_is_const
    list = Bindings::BindingList.new
    list.generate("love.physics.computeLinearStiffness")
    list.generate("Body:getKinematicState")
    files = BindingsHelper.generator(list:).files
    code = files.fetch("ext/lota/native/generated/physics.cpp")

    assert_includes code, %(#include "box2d/b2_body.h")
    assert_includes files.fetch("ext/lota/native/generated/physics_body.cpp"), %(#include "box2d/b2_math.h")
    assert_includes code, "NumberOrText<double> damping_ratio, const Body *body1,"
  end

  # LÖVE registers w_WheelJoint_setStiffness as both setSpringStiffness
  # and setStiffness (wrap_WheelJoint.cpp:153-157): the file defines the
  # C++ function once, and binds it under both names.
  def test_a_function_two_lua_names_share_is_defined_once
    list = Bindings::BindingList.new
    list.generate("WheelJoint:setSpringStiffness")
    list.generate("WheelJoint:setStiffness")
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/physics_joints.cpp")

    assert_equal 1, code.scan("void w_WheelJoint_setStiffness(").size
    assert_includes code, '.method("set_spring_stiffness", &w_WheelJoint_setStiffness'
    assert_includes code, '.method("set_stiffness", &w_WheelJoint_setStiffness'
  end

  # luax_pushjoint pushes a Joint as the class its type names, or nil
  # (wrap_Joint.cpp:44-76), as Rice wraps a Joint pointer, so
  # w_GearJoint_getJoints returns its two Joints as engine objects.
  def test_a_joint_pushed_by_luax_pushjoint_is_an_engine_object
    port = port("GearJoint:getJoints")

    assert_includes port.definition, "results.push(j1, false);"
    assert_match(/-> \[Joint, Joint\]\z/, port.rbs)
  end

  # w_CircleShape_setPoint reads both its numbers inside the engine call,
  # with one reader, so each takes the name of the engine's parameter its
  # own read is passed as (CircleShape.h:75, setPoint(float x, float y)).
  def test_reads_inside_one_engine_call_take_their_own_parameters_names
    assert_includes port("CircleShape:setPoint").definition,
      "void w_CircleShape_setPoint(CircleShape &c, NumberOrText<double> x, NumberOrText<double> y) {"
  end

  # luax_markdeprecated prints a notice naming the game's line that called
  # the function, which only Ruby knows, so the port leaves the mark out
  # and Lota's Ruby makes it: each function the list generates whose wrap
  # function marks itself deprecated is marked by its Ruby name in lib.
  def test_a_deprecated_function_is_marked_by_the_ruby_that_calls_its_port
    refute_includes port("ChainShape:getChildEdge").definition, "markdeprecated"
    lib = Dir[File.join(ROOT, "lib/**/*.rb")].map { |path| File.read(path) }.join
    deprecated = BindingsHelper.list.generated.map { |binding| entry(binding.love_name) }.select { |found| found.analysis.deprecation }

    refute_empty deprecated
    deprecated.each do |found|
      assert_includes lib, "Deprecation.mark(#{found.translation.ruby_name.dump}",
        "#{found.function.love_name} marks itself deprecated, so its Ruby must mark it"
    end
  end

  # w_Shape_getFilterData fills a C array, which the port declares as a
  # std::array, as clang-tidy's modernize-avoid-c-arrays asks, passes by
  # its data(), and reads with at().
  def test_a_c_array_becomes_a_std_array
    code = port("Shape:getFilterData").definition

    assert_includes code, "std::array<int, 3> v{};\nt.getFilterData(v.data());\nresults.push(v.at(0), false);"
  end

  # A statement the port leaves calling Lua, such as w_TextBatch_set's
  # luax_checkcoloredstring, would not compile, so the port refuses it.
  def test_a_port_that_still_reaches_lua_is_refused
    error = assert_raises(Bindings::Port::Unsupported) { port("TextBatch:set").definition }

    assert_match(/\ATextBatch:set still reaches Lua after its port: /, error.message)
  end

  # A class named as another of LÖVE's modules, as Font is named as
  # love.font, lives under the module that registers it, as
  # Lota::Native::Graphics::Font, since Lota::Native::Font is love.font's.
  # Data, registered by love.data itself, stays where it is.
  def test_a_class_named_as_another_module_lives_under_its_own
    list = Bindings::BindingList.new
    list.generate("Font:getHeight")
    list.generate("Data:getSize")
    files = BindingsHelper.generator(list:).files

    assert_includes files.fetch("ext/lota/native/generated/graphics_objects.cpp"),
      %(Rice::define_class_under<Font>(Rice::define_module_under(native, "Graphics"), "Font"))
    assert_includes files.fetch("ext/lota/native/generated/data.cpp"), %(Rice::define_class_under<Data>(native, "Data"))
    rbs = files.fetch("sig/_internal/lota/native/generated.rbs")
    assert_match(/^    module Graphics\n      class Font\n        def height: \(\) -> Float\n      end\n    end$/, rbs)
    assert_match(/^    class Data\n/, rbs)
  end

  # A wrap file that names an object's class with its namespace
  # (luax_checktype<image::ImageData>, as w_setIcon does) is ported with
  # that spelling, where the module's own namespace does not hold the
  # class: ImageData alone is not in love::window.
  def test_a_class_the_wrap_file_names_with_its_namespace_keeps_it_in_the_port
    list = Bindings::BindingList.new
    list.generate("love.window.setIcon")
    cpp = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/window.cpp")

    assert_includes cpp, "bool w_setIcon(image::ImageData *i)"
  end

  # A class outside that module names the class by its module, since Font
  # alone is love.font's there: TextBatch:getFont returns a
  # Graphics::Font.
  def test_a_class_outside_the_module_names_the_class_by_its_module
    list = Bindings::BindingList.new
    list.generate("Font:getHeight")
    list.generate("TextBatch:getFont")
    list.generate("TextBatch:setFont")
    rbs = BindingsHelper.generator(list:).files.fetch("sig/_internal/lota/native/generated.rbs")

    assert_includes rbs, "def font: () -> Graphics::Font"
    assert_includes rbs, "def set_font: (Graphics::Font f) -> nil"
  end

  # A module does too: love.filesystem.unmount takes a Data, which lives
  # under love.data's Lota::Native::Data.
  def test_a_module_outside_the_module_names_the_class_by_its_module
    list = Bindings::BindingList.new
    list.generate("love.data.newDataView")
    list.generate("Data:getSize")
    list.generate("love.filesystem.unmount", assume: { "luax_istype(L, 1, Data::type)" => true }, reason: "a test")
    rbs = BindingsHelper.generator(list:).files.fetch("sig/_internal/lota/native/generated.rbs")

    assert_includes rbs, "def self.unmount: (Data::Data data) -> bool"
    assert_includes rbs, "def self.new_data_view: (Data data,"
  end

  # ImageData:encode returns love.filesystem's FileData, whose header is
  # neither love.image's nor common's, but the one another module has.
  def test_a_type_of_another_module_includes_that_modules_header
    list = Bindings::BindingList.new
    list.generate("ImageData:encode")

    assert_includes BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/image.cpp"),
      %(#include "filesystem/FileData.h")
  end

  # What clang-tidy refuses as redundant: a string copied through
  # c_str() into a std::string again, and a cast of a parameter to the
  # pointer type it has.
  def test_redundant_copies_and_casts_are_left_out
    assert_includes port("ImageData:encode").definition, %(std::string filename = "Image." + format;)
    assert_includes port("FileData:getFilename").definition, "return t.getFilename();"
    assert_includes port("ImageData:paste").definition, "t.paste(src, dx.value, dy.value, value_or(sx, 0), value_or(sy, 0),"
  end

  # w_Texture_setWrap fills the sampler state's fields through
  # getConstant, and w_Texture_setDepthSampleMode assigns a field of one
  # of them, so neither may declare the state const.
  def test_a_local_whose_nested_fields_change_is_not_const
    assert_includes port("Texture:setWrap").definition, "\nSamplerState s = t.getSamplerState();"
    assert_includes port("Texture:setDepthSampleMode").definition, "\nSamplerState s = t.getSamplerState();"
    assert_includes port("Texture:getFilter").definition, "const SamplerState &s = t.getSamplerState();"
  end

  # w_Texture_getDebugName pushes a string, or nil for a texture with no
  # name, so its one result is a std::optional that is empty for nil.
  def test_a_value_pushed_or_nil_returns_an_optional
    port = port("Texture:getDebugName")

    assert_includes port.definition, "std::optional<std::string> w_Texture_getDebugName(const Texture &t)"
    assert_includes port.definition, "return std::nullopt;"
    assert_includes port.rbs, "-> String?"
  end

  # w_Texture_getFormat names a PixelFormat, which common/pixelformat.h
  # declares with its getConstant, as clang-tidy's misc-include-cleaner
  # asks.
  def test_a_pixel_format_includes_its_header
    list = Bindings::BindingList.new
    list.generate("Texture:getFormat")

    assert_includes BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics_objects.cpp"),
      %(#include "common/pixelformat.h")
  end

  # w_Source_setRolloff compares with .0f, a float literal clang-tidy's
  # readability-uppercase-literal-suffix asks to write .0F.
  def test_a_float_literal_with_no_leading_digit_gets_an_uppercase_suffix
    code = port("Source:setRolloff").definition

    assert_includes code, "< .0F"
    refute_includes code, ".0f"
  end

  # w_setDopplerScale reads its scale with luax_checkfloat, which returns
  # a float, so the port casts the double Rice passes to one, as clang-tidy's
  # narrowing-conversions check asks.
  def test_a_float_read_is_cast_to_float
    assert_includes port("love.audio.setDopplerScale").definition, "setDopplerScale(static_cast<float>(scale.value))"
  end

  # w_Texture_getMipmapFilter pushes the negated lodBias, a float.
  def test_a_negated_field_has_the_fields_type
    assert_includes port("Texture:getMipmapFilter").definition, "results.push(static_cast<double>(-s.lodBias), false);"
  end

  def test_a_pointer_to_what_new_makes_is_declared_auto
    assert_includes port("Transform:__mul").definition, "auto *t3 = new Transform(t1.getMatrix() * t2->getMatrix());"
  end

  def test_errors_become_engine_exceptions
    assert_includes port("love.graphics.getLineStyle").definition, %(throw love::Exception("Unknown line style");)
  end

  # LÖVE takes a list as a table or as every argument that is left, with a
  # loop for each (wrap_Keyboard.cpp:46-87). Ruby passes an Array for both.
  def test_a_list_read_from_a_table_is_read_from_an_array
    port = port("love.keyboard.isDown", assume: { "lua_istable(L, 1)" => true })

    assert_equal "def self.native: (Array[text_or_number] values) -> bool", port.rbs
    assert_includes port.definition, "bool w_isDown(Rice::Array values_given)"
    assert_includes port.definition, "const int num = static_cast<int>(ruby::length(values));"
    assert_includes port.definition, <<~CPP
      const std::string name = ruby::read<TextOrNumber>(ruby::element(values, i + 1));
      if (!Keyboard::getConstant(name.c_str(), k)) {
      raise_enum_error("key constant", name);
      }
      keylist.push_back(k);
    CPP
  end

  def test_a_list_is_listed_by_its_position
    list = Bindings::BindingList.new
    list.generate("Joystick:isDown", list: 2)

    assert_equal({ "lua_istable(L, 2)" => true }, list.generated.first.assume)
  end

  # w_newPolygonShape's vertices start after a Body that may come first
  # (wrap_Physics.cpp:399-444). Ruby always passes one, or nil for the form
  # without it, so they start at 2.
  def test_a_position_worked_out_from_an_object_that_may_come_first_is_a_number
    port = port("love.physics.newPolygonShape", assume: { "body" => true, "lua_istable(L, 2)" => true })

    assert_equal "def self.native: (Body? body, Array[number_or_text] values) -> PolygonShape", port.rbs
    assert_includes port.definition, "PolygonShape * w_newPolygonShape(Body *body, Rice::Array values_given)"
    assert_includes port.definition, "ruby::element(values, 1 + (i * 2))"
    assert_includes port.definition, "const int argc = static_cast<int>(ruby::length(values));"
    refute_includes port.definition, "bodyidx"
  end

  # w_newChainShape passes its count of vertices, a size_t, for an int
  # (wrap_Physics.cpp:488), which clang-tidy refuses.
  # w_arc keeps the position after the arc mode in startidx
  # (wrap_Graphics.cpp:3726-3760).
  def test_a_position_that_depends_on_an_earlier_argument_is_a_number_in_each_form
    test = "lua_type(L, 2) == LUA_TSTRING"

    assert_includes port("love.graphics.arc", assume: { test => false }).rbs,
      "(text_or_number drawmode, number_or_text x, number_or_text y, number_or_text radius,"
    assert_includes port("love.graphics.arc", assume: { test => true }).rbs,
      "(text_or_number drawmode, text_or_number arcmode, number_or_text x,"
  end

  def test_a_position_worked_out_at_run_time_is_refused
    error = assert_raises(Bindings::Port::Unsupported) { port("love.graphics.arc") }

    assert_equal "love.graphics.arc is not readable", error.message
    error = assert_raises(Bindings::Port::Unsupported) { port("love.graphics.arc", assume: { "never" => true }) }
    assert_equal "love.graphics.arc works out a position at run time", error.message
  end

  # w_newCircleShape counts the numbers after the Body in top, which only
  # the tests that pick the form use (wrap_Physics.cpp:307-336).
  def test_a_count_of_the_arguments_that_only_picks_the_form_is_left_out
    code = port("love.physics.newCircleShape", assume: { "body" => true, "top == 1" => true }).definition

    refute_match(/\btop\b/, code)
    assert_includes code, "newCircleShape(body, 0, 0, static_cast<float>(radius.value))"
  end

  def test_a_count_passed_for_an_int_is_cast_to_one
    port = port("love.physics.newChainShape", assume: { "body" => true, "lua_istable(L, 3)" => true })

    assert_includes port.definition, "newChainShape(body, loop_value, coords.data(), static_cast<int>(coords.size()))"
  end

  # luax_optbodyforshape checks a Body it is given as luax_checkbody does, and
  # returns a null pointer for none (wrap_Physics.cpp:298-305).
  def test_an_object_that_may_be_missing_is_checked_only_when_it_is_given
    port = port("love.physics.newPolygonShape", assume: { "body" => true, "lua_istable(L, 2)" => true })

    assert_includes port.definition, <<~CPP
      if (body != nullptr && body->body == nullptr) {
      throw love::Exception("Attempt to use destroyed body.");
      }
    CPP
  end

  # w_Body_getMassData passes the lua_State to a method that Lota's physics
  # patch makes fill four floats (wrap_Body.cpp:158-163).
  def test_a_method_the_patch_makes_fill_floats_returns_each
    port = port("Body:getMassData")

    assert_equal "def native: () -> [Float, Float, Float, Float]", port.rbs
    assert_includes port.definition, "Rice::Array w_Body_getMassData(Body &t)"
    assert_includes port.definition, "t.getMassData(x, y, mass, inertia);\nresults.push(static_cast<double>(x), false);"
  end

  # LÖVE calls a method that may raise in luax_catchexcept, and returns the
  # count that it pushed (wrap_Body.cpp:621-628).
  def test_a_method_the_patch_makes_return_a_list_returns_an_array
    port = port("Body:getShapes")

    assert_equal "def native: () -> Array[Shape]", port.rbs
    assert_includes port.definition, <<~CPP
      const std::vector<Shape *> shapes = t.getShapes();
      Rice::Array results = ruby::array_with_room(shapes.size());
      for (auto *const element : shapes) {
      results.push(element, false);
      }
      return results;
    CPP
  end

  def test_a_list_the_patch_makes_holds_what_the_engine_keeps
    assert_includes port("World:getContacts").definition, "results.push(element.get(), false);"
    assert_includes port("Contact:getPositions").definition, "results.push(static_cast<double>(element), false);"
    assert_equal "def native: () -> Array[Integer]", port("Shape:getMask").rbs
  end

  def test_a_class_that_no_patch_changes_has_no_patched_method
    module_dir = "src/modules/audio"

    assert_equal "float", BindingsHelper.types.methods("Source", "getVolume", module_dir:).first.return_type
    assert_nil BindingsHelper.types.patched_method("Source", "getVolume", module_dir:)
  end

  # The patch's Joint::getReactionForce takes a number that LÖVE's reads from
  # the lua_State itself, where nothing in the wrap function shows how.
  def test_a_patched_method_that_takes_a_number_is_refused
    error = assert_raises(Bindings::Port::Unsupported) { port("Joint:getReactionForce") }

    assert_equal "Joint:getReactionForce is not readable", error.message
  end

  # w_newFrictionJoint declares its second anchor for both of its forms, and
  # reads it in one (wrap_Physics.cpp:530-543).
  def test_a_variable_the_bound_form_reads_is_declared_where_it_reads_it
    port = port("love.physics.newFrictionJoint", assume: { "lua_gettop(L) >= 6" => true })

    assert_includes port.rbs, "number_or_text x_b, number_or_text y_b, ?bool? collide_connected) -> FrictionJoint"
    refute_includes port.definition, "float xB"
  end

  # w_setX reads its number into a variable that the pointer's position filled
  # (wrap_Mouse.cpp).
  def test_a_variable_that_is_used_before_the_read_stays_where_it_is
    assert_includes port("love.mouse.setX").definition, "instance()->getPosition(x, y);\nx = argument1.value;"
  end

  # luax_checkstandardtransform hands a lambda the matrix of a Transform, or of
  # the numbers in its place (wrap_SpriteBatch.h:32-64), which Ruby passes as
  # one Array.
  def test_a_placement_is_a_transform_or_an_array
    port = port("love.graphics.drawInstanced")

    assert_equal "def self.native: (Mesh t, number_or_text instancecount, (Array[number_or_text] | Transform) placement) -> nil", port.rbs
    assert_includes port.definition, <<~CPP
      const Rice::Object placement = std::move(placement_given);
      instance()->drawInstanced(t, graphics_module::standard_transform(placement), instancecount.value);
    CPP
  end

  def test_a_function_is_bound_by_hand_on_a_ground_the_list_has
    list = Bindings::BindingList.new
    list.bound_by_hand("love.timer.sleep", ground: :ruby, reason: "releases Ruby's lock")

    assert_equal :ruby, list.hand_written.first.ground
    error = assert_raises(Bindings::BindingList::Invalid) { list.bound_by_hand("Data:getSize", ground: :hard, reason: "is long") }
    assert_equal "Data:getSize is bound by hand on a ground that isn't one: hard", error.message
  end

  # w_isConvex pushes a point's two coordinates, then reads the first from
  # beneath the second (wrap_Math.cpp:227-235).
  def test_an_element_is_the_one_pushed_at_its_place_on_the_stack
    code = port("love.math.isConvex", assume: { "lua_istable(L, 1)" => true }).definition

    assert_includes code, "v.x = static_cast<float>(ruby::read<NumberOrText<double>>(ruby::element(values, i)));"
    assert_includes code, "v.y = static_cast<float>(ruby::read<NumberOrText<double>>(ruby::element(values, i+1)));"
  end

  # w_play reads its table in a helper, readSourceList (wrap_Audio.cpp:119-136).
  def test_a_helper_that_reads_a_table_reads_the_array
    port = port("love.audio.play", assume: { "lua_istable(L, 1)" => true })

    assert_equal "def self.native: (Array[Source] values) -> bool", port.rbs
    assert_includes port.definition, "sources.at(i) = ruby::read<Source *>(ruby::element(values, i+1));"
    assert_equal ["Source"], port.argument_classes
  end

  # w_pause holds the list it returns in an auto (wrap_Audio.cpp:184-198).
  def test_a_list_held_in_an_auto_has_the_type_the_engine_returns
    others = { "lua_isnone(L, 1)" => true, "lua_istable(L, 1)" => false, "lua_gettop(L) > 1" => false }
    port = port("love.audio.pause", assume: others)

    assert_equal "def self.native: () -> Array[Source]", port.rbs
    assert_includes port.definition, "for (auto *const element : sources) {"
  end

  # w_setColor sets its Colorf's fields one by one (wrap_Graphics.cpp:2530-2533).
  def test_a_value_set_field_by_field_is_made_by_its_constructor
    port = port("love.graphics.setColor", assume: { "lua_istable(L, 1)" => false })

    assert_includes port.definition, "const Colorf c(static_cast<float>(r.value), static_cast<float>(g.value), " \
      "static_cast<float>(b.value), static_cast<float>(value_or(a, 1.0)));\ninstance()->setColor(c);"
    assert_empty BindingsHelper.types.constructed_fields("Rect")
  end

  # clang-tidy refuses a number with no name above four. w_File_tell compares
  # its position with the largest integer a double holds exactly
  # (wrap_File.cpp:213-225), and w_Decoder_decode divides a bit depth by the
  # bits of a byte (wrap_Decoder.cpp:75-96).
  def test_a_number_in_the_body_is_named_for_what_it_limits_or_divides
    tell = port("File:tell").definition

    assert_includes tell, "constexpr auto pos_limit = 0x20000000000000LL;"
    assert_includes tell, "if (pos >= pos_limit) {"

    decode = port("Decoder:decode").definition

    assert_includes decode, "constexpr auto bit_depth_divisor = 8;"
    assert_includes decode, "t.getBitDepth() / bit_depth_divisor * t.getChannelCount()"
  end

  # A number clang-tidy lets stand, and one inside a message, stay as they are.
  def test_a_number_that_needs_no_name_stays_as_it_is
    refute_includes port("File:getSize").definition, "_limit = -1"
    assert_includes port("Data:getSize").definition, "getSize()"
  end

  # w_Joystick_getPlayerIndex pushes index >= 0 ? index + 1 : index
  # (wrap_Joystick.cpp:192-198).
  def test_a_choice_between_two_values_has_the_type_of_the_first
    assert_equal "def native: () -> Integer", port("Joystick:getPlayerIndex").rbs
  end

  # LÖVE's headers don't say that GraphicsReadback::getImageData returns a
  # null pointer until the readback is complete (GraphicsReadback.cpp:128-133).
  def test_an_object_listed_as_nil_at_times_is_typed_so
    list = Bindings::BindingList.new
    list.generate("GraphicsReadback:getImageData", nil_when: "the readback isn't complete")
    port = BindingsHelper.generator(list:).ports.first

    assert_equal "def image_data: () -> ImageData?", port.rbs
    assert_raises(Bindings::BindingList::Invalid) { list.generate("Video:getSource", nil_when: " ") }
  end

  # luaL_checklstring also writes the string's length into the variable
  # its third argument points to, as w_ByteData_setString reads its size
  # (wrap_ByteData.cpp:49-51). A port that made the string a parameter
  # would leave that variable as it was declared, so it refuses the read.
  def test_a_string_read_with_its_length_is_refused
    error = assert_raises(Bindings::Port::Unsupported) { port("ByteData:setString").definition }

    assert_equal "ByteData:setString reads a string's length into size, which the port does not write",
      error.message
  end

  def test_a_body_the_port_cannot_write_is_refused_by_name
    error = assert_raises(Bindings::Port::Unsupported) { port("love.graphics.clear") }

    assert_equal "love.graphics.clear is not readable", error.message
    assert_raises(Bindings::Port::Unsupported) { port("love.keyboard.isDown") }
  end

  def test_native_names_follow_the_rules_except_writers_and_listed_exceptions
    generator = BindingsHelper.generator

    assert_equal "set_line_width", generator.native_name(entry("love.graphics.setLineWidth"))
    assert_equal "canvas?", generator.native_name(entry("Texture:isCanvas"))
    assert_equal "new_canvas", generator.native_name(entry("love.graphics.newCanvas"))
    assert_equal "state=", generator.native_name(entry("RandomGenerator:setState"))
    assert_equal "*", generator.native_name(entry("Transform:__mul"))
  end

  # Rule 22 gives LÖVE's internals no name in Lota's API, but Lota's Ruby
  # calls their bindings.
  def test_an_internals_native_name_is_the_rules_name_for_it_without_its_underscore
    generator = BindingsHelper.generator

    assert_equal "random_generator", generator.native_name(entry("love.math._getRandomGenerator"))
    assert_equal "set_source", generator.native_name(entry("Video:_setSource"))
    assert_equal "new_video", generator.native_name(entry("love.graphics._newVideo"))
    assert_nil entry("Video:_setSource").translation.name
  end

  def test_main_thread_modules_come_from_lovees_thread_module
    assert_equal %w[window graphics], BindingsHelper.generator.main_thread_modules
  end

  # LÖVE's Font:getWidth measures text it is given, or the glyph a number is
  # the code point of (wrap_Font.cpp:90-104). Rice passes one C++ type for
  # an argument, so each form is a binding, and Ruby calls one or the other.
  def test_each_form_of_a_function_is_a_binding_of_its_own
    list = Bindings::BindingList.new
    text = "lua_type(L, 2) == LUA_TSTRING"
    list.generate_forms("Font:getWidth", { "text_width" => { text => true }, "glyph_width" => { text => false } })
    code = BindingsHelper.generator(list:).files.fetch("ext/lota/native/generated/graphics_objects.cpp")

    assert_includes code, "double w_Font_getWidth_text_width(Font &t, const TextOrNumber &str)"
    assert_includes code, "double w_Font_getWidth_glyph_width(Font &t, NumberOrText<double> glyph)"
    assert_includes code, %(.method("text_width", &w_Font_getWidth_text_width, Rice::Arg("str")))
    assert_includes code, %(.method("glyph_width", &w_Font_getWidth_glyph_width, Rice::Arg("glyph")))
    assert_equal ["Font:getWidth"], list.love_names
  end

  def test_forms_that_leave_one_of_loves_out_are_refused
    text = "lua_type(L, 2) == LUA_TSTRING"
    error = assert_raises(Bindings::BindingList::Invalid) do
      Bindings::BindingList.new.generate_forms("Font:getWidth", { "text_width" => { text => true } })
    end

    assert_equal "Font:getWidth has no form where #{text} is false", error.message
  end

  # Ruby passes nil for a Body, and so never calls LÖVE's form without one.
  def test_a_form_that_is_never_called_is_left_out_with_its_reason
    list = Bindings::BindingList.new
    forms = { "new_circle_shape" => { "body" => true } }
    list.generate_forms("love.physics.newCircleShape", forms, always: { "body" => "Ruby passes nil" })

    assert_equal ["new_circle_shape"], list.generated.map(&:native)
    assert_raises(Bindings::BindingList::Invalid) do
      Bindings::BindingList.new.generate_forms("love.physics.newCircleShape", forms, always: { "body" => " " })
    end
  end

  def test_a_limited_form_needs_a_reason
    list = Bindings::BindingList.new

    assert_raises(Bindings::BindingList::Invalid) { list.generate("love.graphics.rectangle", arguments: 5) }
    assert_raises(Bindings::BindingList::Invalid) { list.generate("love.graphics.rectangle", unraised: { "No canvas" => " " }) }
    assert_raises(Bindings::BindingList::Invalid) { list.generate("love.graphics.rectangle", left_out: { "lua_istable 1" => nil }) }
    assert_raises(Bindings::BindingExceptions::Invalid) do
      Bindings::BindingExceptions.new.native_name("X:y", as: "z", reason: " ")
    end
  end

  # Where LÖVE runs Lua in place of a wrap function's C++, the generator
  # refuses to port the C++, and a hand-written binding of it must say it
  # ports the Lua; a function no Lua replaces cannot claim to.
  def test_a_function_lua_replaces_is_ported_from_the_lua_alone
    generated = Bindings::BindingList.new
    generated.generate("ImageData:getPixel")
    error = assert_raises(Bindings::Generator::Failure) { BindingsHelper.generator(list: generated).files }
    assert_includes error.message, "ImageData:getPixel: LÖVE runs src/modules/image/wrap_ImageData.lua:395 in place " \
      "of its C++ when LÖVE runs on LuaJIT"
    assert_includes error.message, "list it with bound_from_lua"

    by_hand = Bindings::BindingList.new
    by_hand.bound_by_hand("SoundData:getSample", ground: :cost, reason: "ports the Lua")
    assert_raises(Bindings::Generator::Failure) { BindingsHelper.generator(list: by_hand).files }

    claimed = Bindings::BindingList.new
    claimed.bound_from_lua("ImageData:paste")
    error = assert_raises(Bindings::Generator::Failure) { BindingsHelper.generator(list: claimed).files }
    assert_includes error.message, "no wrap_*.lua file replaces its C++"

    ported = Bindings::BindingList.new
    ported.bound_from_lua("ImageData:getPixel")
    ported.generate("Data:getSize")
    assert BindingsHelper.generator(list: ported).files
  end

  def test_every_listed_function_is_in_lovees_api_once
    names = BindingsHelper.list.love_names

    assert_equal names.uniq, names
    names.each { |name| assert entry(name), name }
  end

  # The other half of the check above: every function LÖVE registers is
  # listed, generated, bound by hand with its reason, or ported from its
  # Lua, so a function the list forgets fails here rather than go unbound
  # without a word.
  def test_every_function_in_lovees_api_is_listed
    listed = BindingsHelper.list.love_names
    registered = survey.catalog.functions.map(&:love_name)

    assert_empty registered - listed
  end

  # Ruby gives a writer everything after its = as one Array, so a writer
  # of several values (rule 6) must refuse an extra one itself (rule 44),
  # and test/native/extra_arguments.rb must call it with one.
  def test_every_writer_of_several_values_is_called_with_one_too_many
    writers = BindingsHelper.list.love_names.map { |love_name| translation(love_name) }
      .select { |translation| translation.rules.include?(6) }.map(&:ruby_name)

    assert_empty writers.uniq - ExtraArguments.listed
  end

  def test_every_exception_names_a_generated_function
    generated = BindingsHelper.list.generated.map(&:love_name)

    BindingsHelper.exceptions.names.each { |name| assert_includes generated, name.love_name }
  end

  # The rules give each bound function the Ruby name lib/ already
  # defines, so the generator and the hand-written Ruby agree. No rule
  # names RandomGenerator:_random and love.math._getRandomGenerator, the
  # hooks of LÖVE's Lua wrappers, which Lota::Math::RandomGenerator and
  # Lota::Math call themselves; and love.event._setDefaultModalDrawCallback
  # and love.filesystem's init, setSource, and _setAndroidSaveExternal only
  # Lota::Boot, as they serve only boot.lua; Video:_setSource and love.graphics._newVideo
  # only Lota::Graphics::Video, whose source= and new port the Lua of
  # wrap_Video.lua and wrap_Graphics.lua that calls them. love.event.poll_i
  # is the iterator wrap_Event.lua's poll returns, which Lota::Event.poll
  # returns as an Enumerator instead.
  UNWRITTEN = %w[
    RandomGenerator:_random
    Video:_setSource
    love.event._setDefaultModalDrawCallback
    love.event.poll_i
    love.filesystem._setAndroidSaveExternal
    love.filesystem.init
    love.filesystem.setSource
    love.graphics._newVideo
    love.math._getRandomGenerator
  ].freeze

  def test_lib_defines_the_name_the_rules_give_each_bound_function
    list = BindingsHelper.list
    missing = list.love_names.reject do |love_name|
      defined_in_lib?(translation(love_name))
    end

    assert_equal UNWRITTEN, missing.sort
  end

  def defined_in_lib?(translation)
    name = translation.name or return false
    return constant("#{translation.scope}::#{name.delete_suffix('.new')}").respond_to?(:new) if name.end_with?(".new")

    owner = constant(translation.scope) or return false
    translation.singleton ? owner.respond_to?(name) : owner.method_defined?(name)
  end

  # The constant named +path+, or nil.
  def constant(path)
    path.split("::").reduce(Object) do |scope, name|
      return nil unless scope.const_defined?(name, false)

      scope.const_get(name, false)
    end
  end

  # The name table Lota::ErrorMessage translates LÖVE's messages with
  # (doc/contributors/design/translation.md): every function a rule names, with
  # the Ruby name the rules give it, sorted by LÖVE's name; a function no rule
  # names is not in it.
  def test_the_name_table_gives_each_function_the_name_the_rules_give_it
    table = BindingsHelper.generator.name_table

    assert_equal "Lota::Window.title=", table.fetch("love.window.setTitle")
    assert_equal "Lota::Window.set_mode", table.fetch("love.window.setMode")
    assert_equal "Lota::Graphics::Canvas.new", table.fetch("love.graphics.newCanvas")
    assert_equal "Lota::Image::ImageData#pixel", table.fetch("ImageData:getPixel")
    refute table.key?("love.math._getRandomGenerator")
    assert_equal table.keys.sort, table.keys
  end

  # The table is written as Ruby, a Hash literal that the magic comment
  # makes deeply frozen and so shareable between Ractors, and it reads
  # back as the table itself.
  def test_the_name_table_is_written_as_a_shareable_ruby_hash
    source = BindingsHelper.generator.files.fetch("lib/lota/error_message/names.rb")
    names = in_tree do |root|
      write(root, "names.rb", source)
      load(File.join(root, "names.rb"), wrap = Module.new)
      wrap::Lota::ErrorMessage::NAMES
    end

    assert_includes source, %(  "love.window.setTitle" => "Lota::Window.title=",\n)
    assert_match(/\A# frozen_string_literal: true\n\n#--\n# SPDX-.*#\+\+\n\n# shareable_constant_value: literal\n\n# GENERATED /m, source)
    assert_equal BindingsHelper.generator.name_table, names
    assert Ractor.shareable?(names)
    refute BindingsHelper.generator.files.key?("ext/lota/native/generated/names.hpp")
  end

  # The RuboCop cop for rule 4 (lib/lota/rubocop) lists the module functions
  # that return an Array: those the rules give rule 4, never a predicate
  # (rule 8) or an instance method, grouped by module.
  def test_the_rule_four_methods_are_the_module_functions_that_return_several_values
    table = BindingsHelper.generator.rule_four_methods

    assert_equal %w[global_position position], table.fetch("Lota::Mouse")
    assert_includes table.fetch("Lota::Window"), "mode"
    refute_includes table.fetch("Lota::Mouse"), "x"
    refute(table.values.flatten.any? { |name| name.end_with?("?", ".new") })
    assert_equal table.keys.sort, table.keys
    assert(table.values.all? { |names| names.sort == names && names.uniq == names })
    refute table.key?("Lota::Filesystem::File")
  end

  # love.filesystem.write is rule 4's own example (translation.md), and
  # returns true, or nil and a message, through w_write_or_append.
  def test_the_rule_four_methods_include_the_filesystem_writes
    assert_includes BindingsHelper.generator.rule_four_methods.fetch("Lota::Filesystem"), "write"
    assert_includes BindingsHelper.generator.rule_four_methods.fetch("Lota::Filesystem"), "append"
  end

  # The table is written as Ruby the cop loads, which reads back as the
  # table itself, and is checked for drift with the other generated files.
  def test_the_rule_four_methods_are_written_as_a_shareable_ruby_hash
    source = BindingsHelper.generator.files.fetch("lib/lota/rubocop/rule_four_methods.rb")
    table = in_tree do |root|
      write(root, "methods.rb", source)
      load(File.join(root, "methods.rb"), wrap = Module.new)
      wrap::RuboCop::Cop::Lota::RULE_FOUR_METHODS
    end

    assert_match(/\A# frozen_string_literal: true\n\n#--\n# SPDX-.*#\+\+\n\n# shareable_constant_value: literal\n\n#--\n# GENERATED .*?#\+\+\n\n/m, source)
    # The doc comments are on the signatures, in sig/.
    refute_match(/^ *# .*\n *(?:module|RuboCop::)/, source.sub(/\A.*?^#\+\+\n\n(?=module)/m, ""))
    assert_equal BindingsHelper.generator.rule_four_methods, table
    assert Ractor.shareable?(table)
  end

  def test_the_committed_bindings_match_the_generator
    assert_empty BindingsHelper.generator.problems
  end

  # The drift gate, against a copy of the generated files: an edit, a
  # missing file, and a stale one each fail it.
  def test_the_drift_gate_reports_edited_missing_and_stale_files
    in_tree do |root|
      FileUtils.mkdir_p(File.join(root, "vendor"))
      File.symlink(BindingsHelper::LOVE, File.join(root, "vendor/love"))
      FileUtils.mkdir_p(File.join(root, "ext"))
      FileUtils.cp(File.join(ROOT, "ext/.clang-format"), File.join(root, "ext/.clang-format"))
      generator = BindingsHelper.generator(root:)
      generator.write

      assert_empty generator.problems
      File.write(File.join(root, "ext/lota/native/generated/timer.cpp"), "// edited\n", mode: "a")
      File.delete(File.join(root, "sig/_internal/lota/native/generated.rbs"))
      write(root, "ext/lota/native/generated/stale.cpp", "")
      problems = generator.problems

      assert_includes problems, "ext/lota/native/generated/timer.cpp differs from what the generator writes:"
      assert_includes problems, "  - // edited"
      assert_includes problems, "sig/_internal/lota/native/generated.rbs does not exist; generate it"
      assert_includes problems, "ext/lota/native/generated/stale.cpp is no longer generated; remove it"
      generator.write

      assert_empty generator.problems
    end
  end
end
