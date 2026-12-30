# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Bindings
  # The C++ files the generated bindings are written in, one for each of
  # LÖVE's modules, or several for a large one, with the header that declares
  # what each file defines and the CMake list of them. Enumerating it yields
  # each file's name and the ports it holds, in the order of the names.
  class SourceFiles
    include Enumerable

    # The parts, each a file of its own, of the modules whose bindings take
    # too long to compile as one: a contributor's change to one source has
    # to be built and checked within a minute, and a file of 200 bindings
    # takes half of that on Windows. A part holds the ports of the wrap
    # files its pattern matches, and the rest stay in the module's own
    # file, so a binding added to one moves no other.
    PARTS = {
      "graphics" => { /\Awrap_ParticleSystem\./ => "particle_system", /\Awrap_(?!Graphics\.)/ => "objects" },
      "physics" => { /\Awrap_Body\./ => "body", /Joint\.cpp\z/ => "joints" },
    }.freeze

    # The headers of LÖVE's that a file needs for a name its code never
    # shows, as clang-tidy's misc-include-cleaner asks, each by what in the
    # code needs it.
    UNNAMED_HEADERS = {
      # Joystick:hasSensor's using namespace love::sensor, for its Sensor
      # (wrap_Joystick.cpp:384).
      '"sensor/Sensor.h"' => /\blove::sensor\b/,
      # A sampler state's depthSampleMode goes to the getConstant of
      # CompareMode, a type no port of it names.
      '"graphics/renderstate.h"' => /\bdepthSampleMode\b/,
      # A buffer member's format goes to the getConstant of DataFormat, which
      # no port of it names either.
      '"graphics/vertex.h"' => /\bdecl\.format\b/,
    }.freeze

    # The UNNAMED_HEADERS that +code+ needs, as an include names them.
    def self.unnamed_headers(code) = UNNAMED_HEADERS.select { |_, needs| needs.match?(code) }.keys

    # The name of the file that holds what is ported from the wrap file at
    # +wrap_path+ of love.+module_name+.
    def self.file_of(module_name, wrap_path)
      wrap = File.basename(wrap_path)
      [module_name, PARTS.fetch(module_name, {}).find { |pattern, _| pattern.match?(wrap) }&.last].compact.join("_")
    end

    # The ports in their wrap files' order, each C++ function once: LÖVE
    # registers one function under two Lua names
    # (WheelJoint:setSpringStiffness and setStiffness are both
    # w_WheelJoint_setStiffness, wrap_WheelJoint.cpp:153-157), which Lota
    # binds as two methods of one definition, cited by the name the list
    # gives first. Ruby's sort is not stable, so the list's order breaks
    # the tie, and every machine writes the same file.
    def self.in_file_order(ports)
      ports.each_with_index.sort_by { |port, index| [port.function.wrap.path, port.function.definition.line, index] }
        .map(&:first).uniq(&:cpp_name)
    end

    # [ports] The Ports the generator writes.
    def initialize(ports)
      @files = ports.group_by { |port| SourceFiles.file_of(port.function.module_name, port.function.wrap.path) }.sort.to_h
    end

    def each(&) = @files.each(&)

    # The header that defines every generated binding, under +banner+.
    def header(banner)
      <<~CPP
        #{banner}
        // Defines every generated binding (ext/lota/native/generated/*.cpp)
        // on Lota::Native. native.cpp calls define_generated after the
        // hand-written bindings, so the classes those define already exist.

        #ifndef LOTA_NATIVE_GENERATED_BINDINGS_HPP
        #define LOTA_NATIVE_GENERATED_BINDINGS_HPP

        #include "native/binding.hpp"

        namespace lota::native {

        #{@files.keys.map { |name| "void define_generated_#{name}(const Rice::Module &native);" }.join("\n")}

        inline void define_generated(const Rice::Module &native) {
        #{@files.keys.map { |name| "define_generated_#{name}(native);" }.join("\n")}
        }

        } // namespace lota::native

        #endif // LOTA_NATIVE_GENERATED_BINDINGS_HPP
      CPP
    end

    # The CMake list of the files, under +banner+.
    def cmake(banner)
      <<~CMAKE
        #{banner}
        # The generated bindings, for ext/lota/native/CMakeLists.txt.
        set(LOTA_GENERATED_SOURCES
        #{@files.keys.map { |name| "\tgenerated/#{name}.cpp" }.join("\n")}
        )
      CMAKE
    end
  end
end
