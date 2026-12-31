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
