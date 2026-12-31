# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../engine_helper"
require_relative "../replaced_method"

module Lota
  # What Lota::Graphics says to a game that hands a method the wrong kind of
  # thing, which the game's error screen shows, as LÖVE's does.
  class GraphicsRefusalsTest < Minitest::Test
    include ReplacedMethod

    Graphics = Lota::Graphics

    def setup
      EngineHelper.open_window
      @canvas = Graphics::Canvas.new(2, 2)
      @layers = Graphics::Canvas.new(2, 2, 2)
      @transform = Lota::Math::Transform.new
    end

    def assert_refused(message, &)
      assert_equal message, assert_raises(TypeError, &).message
    end

    def test_one_value_is_not_a_color_to_clear_to
      error = assert_raises(ArgumentError) { Graphics.clear(1) }

      assert_equal "wrong number of arguments (given 1, expected 0 or 3..6)", error.message
    end

    def test_one_number_is_not_a_color
      assert_raises(TypeError) { Graphics.color = 1 }
    end

    def test_copying_a_layered_texture_to_a_buffer_needs_its_slice
      pixels = Graphics::Buffer.new(:float, 64, texel: true)

      assert_refused("wrong argument type nil for slice (expected Integer)") do
        Graphics.copy_texture_to_buffer(@layers, pixels)
      end
    end

    def test_reading_back_needs_an_image_data_to_read_into
      assert_refused("wrong argument type String for dest (expected Lota::Image::ImageData)") do
        Graphics.readback_texture(@canvas, nil, nil, 0, 0, 1, 1, "there")
      end
    end

    def test_a_transform_where_the_quad_of_a_layer_goes_is_refused
      assert_refused("wrong argument type nil (expected Lota::Graphics::Quad)") do
        Graphics.draw_layer(@layers, 1, nil, @transform)
      end
      assert_refused("wrong argument type Lota::Math::Transform (expected Float or Integer)") do
        Graphics.draw_layer(@layers, 1, 3, @transform)
      end
    end

    def test_only_a_texture_is_drawn_with_a_quad_and_a_transform
      quad = Graphics::Quad.new(0, 0, 1, 1, 2, 2)

      assert_refused("wrong argument type Lota::Graphics::SpriteBatch (expected Lota::Graphics::Texture)") do
        Graphics.draw(Graphics::SpriteBatch.new(@canvas), quad, @transform)
      end
    end

    def test_what_cannot_be_drawn_is_refused_with_a_transform_too
      assert_match(/\Awrong argument type String \(expected Lota::Graphics::Texture, /,
        assert_raises(TypeError) { Graphics.draw("card", @transform) }.message)
    end

    def test_only_a_texture_has_layers
      assert_refused("wrong argument type String (expected Lota::Graphics::Texture)") { Graphics.draw_layer("card", 1) }
    end

    def test_indirect_drawing_needs_a_mesh_and_dispatching_a_shader
      assert_refused("wrong argument type Symbol (expected Lota::Graphics::Mesh)") { Graphics.draw_indirect(:mesh, nil, 1) }
      assert_refused("wrong argument type Symbol (expected Lota::Graphics::Shader)") do
        Graphics.dispatch_indirect(:shader, nil)
      end
    end

    def test_drawing_an_index_buffer_from_a_shader_takes_no_more_than_five_arguments
      indices = Graphics::Buffer.new(:uint16, [0, 1, 2], index: true)

      error = assert_raises(ArgumentError) { Graphics.draw_from_shader(indices, 3, 1, 1, @canvas, :more) }
      assert_equal "wrong number of arguments (given 6, expected 2..5)", error.message
    end

    # Makes each of +calls+, and asserts that it raises +error+ with its message.
    def assert_each_says(error, calls)
      said = calls.keys.map { |call| assert_raises(error, &call).message }

      assert_equal calls.values, said
    end

    def quad = @quad ||= Graphics::Quad.new(0, 0, 1, 1, 2, 2)
    def mesh = @mesh ||= Graphics::Mesh.new([[0, 0], [1, 0], [0, 1]], :triangles)
    def buffer = @buffer ||= Graphics::Buffer.new(:uint32, 5, indirectarguments: true)

    def given(count, expected) = "wrong number of arguments (given #{count}, expected #{expected})"
    def more_than(count) = given("more than #{count}", count)

    # LÖVE ignores the arguments after a Transform. The numbers here are what
    # each form reads.
    def test_a_transform_takes_the_place_of_the_numbers_after_it
      font = Graphics.font
      assert_each_says(ArgumentError, {
        -> { Graphics.push(:all, 1) } => more_than(1),
        -> { Graphics.apply_transform(@transform, 1) } => given(2, 1),
        -> { Graphics.replace_transform(@transform, 1) } => given(2, 1),
        -> { Graphics.draw(@canvas, @transform, 1) } => more_than(2),
        -> { Graphics.draw(@canvas, quad, @transform, 1) } => more_than(3),
        -> { Graphics.draw_layer(@layers, 1, @transform, 1) } => more_than(3),
        -> { Graphics.draw_layer(@layers, 1, quad, @transform, 1) } => more_than(4),
        -> { Graphics.draw_instanced(mesh, 1, @transform, 1) } => more_than(3),
        -> { Graphics.draw_indirect(mesh, buffer, 1, @transform, 1) } => more_than(4),
        -> { Graphics.print("a", @transform, 1) } => more_than(2),
        -> { Graphics.print("a", font, @transform, 1) } => more_than(3),
        -> { Graphics.printf("a", @transform, 9, :left, 1) } => more_than(4),
        -> { Graphics.printf("a", font, @transform, 9, :left, 1) } => more_than(5),
      })
    end

    def test_a_call_with_too_many_arguments_says_how_many_it_takes
      numbers = [1] * 10
      assert_each_says(ArgumentError, {
        -> { Graphics.clear(false, true, true, true) } => given(4, "1..3"),
        -> { Graphics.clear([1, 0, 0], 0, 1, 2) } => given(4, "at most 3"),
        -> { Graphics.arc(:fill, 1, 2, 3, 4) } => given(5, "6..8"),
        -> { Graphics.apply_transform(*numbers) } => given(10, "0..9"),
        -> { Graphics.draw(@canvas, *numbers) } => given("10 numbers", "0..9"),
        -> { Graphics.print("a", *numbers) } => given("10 numbers", "0..9"),
        -> { Graphics.printf("a", *numbers, 1, 1) } => given("12 after the text", "3..11"),
        -> { Graphics.draw_from_shader(:triangles, 3, 1, @canvas, 5) } => given(5, "2..4"),
        -> { Graphics.capture_screenshot("a.png") { nil } } => given("1 and a block", "1 or a block"),
      })
    end

    def test_a_setting_of_too_many_values_says_how_many_it_takes
      assert_each_says(ArgumentError, {
        -> { Graphics.color = 1, 1, 1, 1, 1 } => given(5, "3..4"),
        -> { Graphics.background_color = 1, 1, 1, 1, 1 } => given(5, "3..4"),
        -> { Graphics.color_mask = [true] * 5 } => given(5, "1..4"),
        -> { Graphics.default_filter = :linear, :linear, 1, 1 } => given(4, "1..3"),
        -> { Graphics.default_mipmap_filter = :linear, 1, 1 } => given(3, "1..2"),
        -> { Graphics.blend_mode = :alpha, :alphamultiply, 1 } => given(3, "1..2"),
        -> { Graphics.blend_state = :add, :one, :zero, :one } => given(4, "3 or 6"),
        -> { Graphics.depth_mode = :less, true, 1 } => given(3, "1..2"),
        -> { Graphics.scissor = 1, 2, 3 } => given(3, 4),
        -> { Graphics.stencil_state = :keep, :equal, 1, 1, 1, 1 } => given(6, "1..5"),
        -> { Graphics.stencil_mode = :test, 1, 1 } => given(3, "1..2"),
        -> { Graphics.stencil_test = :greater, 1, 1 } => given(3, "1..2"),
      })
    end

    # LÖVE turns the setting off, and ignores what is after the nil.
    def test_a_nil_that_turns_a_setting_off_stands_alone
      assert_each_says(ArgumentError, {
        -> { Graphics.blend_state = nil, :one } => more_than(1),
        -> { Graphics.color_mask = nil, true } => more_than(1),
        -> { Graphics.stencil_test = nil, 1 } => more_than(1),
      })
    end

    # LÖVE ignores the rest of a rectangle without its x, a place in no
    # destination, and a 2D texture's slice.
    def test_a_copy_refuses_the_arguments_that_one_left_out_makes_useless
      assert_each_says(ArgumentError, {
        -> { Graphics.rectangle(:fill, 0, 0, 1, 1, nil, 1) } => more_than(5),
        -> { Graphics.readback_texture(@canvas, 1) } => more_than(1),
        -> { Graphics.readback_texture_async(@canvas, 1) } => more_than(1),
        -> { Graphics.readback_texture(@canvas, nil, nil, nil, 1) } => more_than(3),
        -> { Graphics.readback_texture(@canvas, nil, nil, 0, 0, 1, 1, nil, 1) } => more_than(7),
        -> { Graphics.readback_texture_async(@canvas, nil, nil, 0, 0, 1, 1, nil, 1) } => more_than(7),
        -> { Graphics.readback_buffer(buffer, 0, 8, nil, 4) } => more_than(4),
        -> { Graphics.copy_buffer_to_texture(buffer, @canvas, 0, 0, 1) } => more_than(4),
        -> { Graphics.copy_buffer_to_texture(buffer, @canvas, 0, 0, nil, nil, nil, 1) } => more_than(6),
        -> { Graphics.copy_texture_to_buffer(@canvas, buffer, 1) } => more_than(2),
        -> { Graphics.copy_texture_to_buffer(@canvas, buffer, nil, nil, nil, 1) } => more_than(4),
      })
    end

    def wrong(type, expected) = "wrong argument type #{type} (expected #{expected})"
    def wrong_for(name, expected) = "wrong argument type Symbol for #{name} (expected Lota::#{expected})"

    def test_a_copy_names_the_argument_that_is_of_the_wrong_kind
      assert_each_says(TypeError, {
        -> { Graphics.readback_buffer(:pixels) } => wrong_for("buffer", "Graphics::GraphicsBuffer"),
        -> { Graphics.readback_buffer(buffer, 0, 8, :bytes) } => wrong_for("dest", "Data::ByteData"),
        -> { Graphics.copy_buffer(:pixels, buffer) } => wrong_for("source", "Graphics::GraphicsBuffer"),
        -> { Graphics.copy_buffer(buffer, :pixels) } => wrong_for("dest", "Graphics::GraphicsBuffer"),
        -> { Graphics.copy_buffer_to_texture(:pixels, @canvas) } => wrong_for("source", "Graphics::GraphicsBuffer"),
        -> { Graphics.copy_buffer_to_texture(buffer, :canvas) } => wrong_for("dest", "Graphics::Texture"),
        -> { Graphics.copy_texture_to_buffer(:canvas, buffer) } => wrong_for("source", "Graphics::Texture"),
        -> { Graphics.copy_texture_to_buffer(@canvas, :pixels) } => wrong_for("dest", "Graphics::GraphicsBuffer"),
      })
    end

    def test_drawing_says_what_it_takes_in_place_of_the_wrong_kind
      indices = Graphics::Buffer.new(:uint16, [0, 1, 2], index: true)
      shader = Graphics::Shader.new("vec4 effect(vec4 c, Image t, vec2 tc, vec2 pc) { return c; }\n")
      assert_each_says(TypeError, {
        -> { Graphics.line(:left, 1) } => wrong("Symbol", "Array or Float"),
        -> { Graphics.print([:card]) } => wrong("Symbol", "String or Array"),
        -> { Graphics.shader = :glow } => wrong("Symbol", "Lota::Graphics::Shader"),
        -> { Graphics.draw_instanced(:mesh, 1) } => wrong("Symbol", "Lota::Graphics::Mesh"),
        -> { Graphics.draw_indirect(mesh, :arguments, 1) } => wrong("Symbol", "Lota::Graphics::GraphicsBuffer"),
        -> { Graphics.dispatch_threadgroups(:shader, 1) } => wrong("Symbol", "Lota::Graphics::Shader"),
        -> { Graphics.dispatch_indirect(shader, :arguments) } => wrong("Symbol", "Lota::Graphics::GraphicsBuffer"),
        -> { Graphics.draw_from_shader(:triangles, 3, 1, :canvas) } => wrong("Symbol", "Lota::Graphics::Texture"),
        -> { Graphics.draw_from_shader_indirect(indices, :arguments) } => wrong_for("argsbuffer", "Graphics::GraphicsBuffer"),
      })
    end

    def test_a_setting_or_a_question_says_what_it_takes_in_place_of_the_wrong_kind
      assert_each_says(TypeError, {
        -> { Graphics.color_mask = true, nil } => wrong("NilClass", "true or false"),
        -> { Graphics.stencil_state = nil, nil } => wrong("NilClass", "Symbol"),
        -> { Graphics.stencil_mode = nil, nil } => wrong("NilClass", "Symbol"),
        -> { Graphics.validate_shader(nil, "") } => wrong("NilClass", "true or false"),
        -> { Graphics.texture_formats(canvas: 1) } => "wrong argument type Integer for canvas (expected true or false)",
        -> { Graphics.texture_formats(canvas: true, readable: 1) } => "wrong argument type Integer for readable (expected true or false)",
        -> { Graphics.capture_screenshot(nil) } =>
          wrong("NilClass", "String, Lota::Thread::Channel, or an object that answers call"),
      })
    end

    # Each form of a call names the method that the game called.
    def test_a_text_in_a_color_that_is_none_names_the_method_that_draws_it
      text = [["red", 0, 0], "card"]
      font = Graphics.font
      calls = {
        "print" => [[], [@transform], [font], [font, @transform]],
        "printf" => [[0, 0, 9], [@transform, 9], [font, 0, 0, 9], [font, @transform, 9]],
      }

      calls.each do |name, forms|
        forms.each do |form|
          error = assert_raises(TypeError) { Graphics.public_send(name, text, *form) }

          assert_equal "bad argument #-4 to 'Lota::Graphics.#{name}' (number expected, got string)", error.message
        end
      end
    end

    def test_an_alignment_is_a_name
      assert_refused("wrong argument type Integer for the alignment (expected Symbol)") do
        Graphics.printf("card", 0, 0, 100, 1)
      end
    end

    # An answer of the engine's that Lota does not expect stops the game.
    def test_a_mipmap_filter_with_no_sharpness_is_an_error
      replacing(Native::Graphics, :default_mipmap_filter, -> { ["linear", nil] }) do
        assert_raises(NoMatchingPatternError) { Graphics.default_mipmap_filter }
      end
      replacing(@canvas.__send__(:native), :mipmap_filter, -> { [nil, 0.0] }) do
        assert_raises(NoMatchingPatternError) { @canvas.mipmap_filter }
      end
    end
  end
end
