# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/bindings/source_files"

# SourceFiles says which C++ file each generated binding is written in.
class BindingSourceFilesTest < Minitest::Test
  Wrap = Data.define(:path)
  Definition = Data.define(:line)
  Function = Data.define(:module_name, :wrap, :definition)
  Port = Data.define(:function, :cpp_name)

  def port(module_name, wrap, line: 1, cpp_name: "w")
    Port.new(Function.new(module_name, Wrap.new("src/modules/#{module_name}/#{wrap}"), Definition.new(line)), cpp_name)
  end

  # One file for all of love.graphics or love.physics took over 30 seconds
  # to compile on Windows, and a change to it has to be built and checked
  # within 60.
  def test_a_large_module_is_written_in_parts_by_wrap_file
    named = {
      ["graphics", "wrap_Graphics.cpp"] => "graphics",
      ["graphics", "wrap_ParticleSystem.cpp"] => "graphics_particle_system",
      ["graphics", "wrap_Font.cpp"] => "graphics_objects",
      ["physics", "box2d/wrap_Physics.cpp"] => "physics",
      ["physics", "box2d/wrap_Body.cpp"] => "physics_body",
      ["physics", "box2d/wrap_RevoluteJoint.cpp"] => "physics_joints",
      ["audio", "wrap_Source.cpp"] => "audio",
    }

    named.each do |(module_name, wrap), name|
      assert_equal name, Bindings::SourceFiles.file_of(module_name, "src/modules/#{module_name}/#{wrap}")
    end
  end

  # A sampler state's depthSampleMode goes to a getConstant that
  # renderstate.h declares, and love::sensor's Sensor is named in Sensor.h.
  def test_code_that_names_no_type_of_a_header_it_needs_gets_that_header
    assert_equal ['"graphics/renderstate.h"'], Bindings::SourceFiles.unnamed_headers("getConstant(s.depthSampleMode.value, str)")
    assert_equal ['"sensor/Sensor.h"'], Bindings::SourceFiles.unnamed_headers("using namespace love::sensor;")
    assert_empty Bindings::SourceFiles.unnamed_headers("t.getHeight();")
  end

  # LÖVE registers one function under two Lua names, which Lota binds as two
  # methods of one definition, cited by the name the list gives first.
  def test_ports_are_ordered_by_wrap_file_and_line_each_function_once
    later = port("graphics", "wrap_Graphics.cpp", line: 9, cpp_name: "w_later")
    first = port("graphics", "wrap_Graphics.cpp", line: 2, cpp_name: "w_twice")
    again = port("graphics", "wrap_Graphics.cpp", line: 2, cpp_name: "w_twice")
    font = port("graphics", "wrap_Font.cpp", line: 30, cpp_name: "w_font")

    ordered = Bindings::SourceFiles.in_file_order([later, first, again, font])

    assert_equal [font, first, later].map(&:object_id), ordered.map(&:object_id)
  end

  # A class method called name would take Class#name's place, which error
  # messages and Minitest ask a class for.
  def test_the_class_still_answers_with_its_name
    assert_equal "Bindings::SourceFiles", Bindings::SourceFiles.name
  end

  def test_each_file_holds_its_ports_and_is_declared_and_listed
    font = port("graphics", "wrap_Font.cpp")
    reset = port("graphics", "wrap_Graphics.cpp")
    quad = port("graphics", "wrap_Quad.cpp")
    files = Bindings::SourceFiles.new([font, reset, quad])

    assert_equal [["graphics", [reset]], ["graphics_objects", [font, quad]]], files.to_a
    header = files.header("// banner")
    assert header.start_with?("// banner\n")
    assert_includes header, "void define_generated_graphics_objects(const Rice::Module &native);"
    assert_includes header, "define_generated_graphics(native);\ndefine_generated_graphics_objects(native);\n"
    assert_includes files.cmake("# banner"), "\tgenerated/graphics.cpp\n\tgenerated/graphics_objects.cpp\n"
  end
end
