# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

module Lota
  # Lota::Graphics and Lota::Window run only on the process's main thread,
  # as LÖVE keeps love.graphics and love.window there
  # (doc/contributors/design/engine.md); every other call raises ThreadError
  # there. Lota::Image and Lota::Filesystem run anywhere, as LÖVE lets love.image
  # and love.filesystem run on its threads.
  class MainThreadTest < Minitest::Test
    include NativeHelper

    PNG = File.binread(File.join(ROOT, "vendor/love/testing/output/expected/love.test.graphics.clear-1.png"))

    def setup
      EngineHelper.open_window
    end

    # Runs the block on another thread and returns what it raised.
    def raised_off_the_main_thread(&block)
      ::Thread.new do
        block.call
        nil
      rescue ThreadError => e
        e
      end.value
    end

    def test_this_suite_runs_on_the_main_thread
      assert_same ::Thread.main, ::Thread.current
    end

    def test_graphics_works_on_the_main_thread
      texture = Lota::Graphics::Canvas.new(2, 2)
      Lota::Graphics.canvas = texture
      Lota::Graphics.clear(0, 1, 0)
      Lota::Graphics.canvas = nil

      assert_equal [0.0, 1.0, 0.0, 1.0], Lota::Graphics.readback_texture(texture).pixel(1, 1)
    end

    def test_graphics_raises_off_the_main_thread
      texture = Lota::Graphics::Canvas.new(2, 2)
      font = Lota::Graphics::Font.new(8)
      font_data = Lota::Filesystem.new_file_data(File.binread(File.join(ROOT, "vendor/love/testing/resources/font.ttf")),
        "font.ttf").first
      image_data = Lota::Image::ImageData.new("resources/love.png")
      calls = {
        "Canvas.new" => -> { Lota::Graphics::Canvas.new(2, 2) },
        "canvas=" => -> { Lota::Graphics.canvas = texture },
        "canvas = nil" => -> { Lota::Graphics.canvas = nil },
        "clear" => -> { Lota::Graphics.clear },
        "readback_texture" => -> { Lota::Graphics.readback_texture(texture) },
        "canvas?" => -> { texture.canvas? },
        "open" => -> { Native::Graphics.open },
        "open?" => -> { Native::Graphics.open? },
        "set_gamma_correct" => -> { Native::Graphics.set_gamma_correct(false) },
        "set_low_power_preferred" => -> { Native::Graphics.set_low_power_preferred(false) },
        "default_renderers" => -> { Native::Graphics.default_renderers },
        "set_renderers" => -> { Native::Graphics.set_renderers(["metal"]) },
        "active?" => -> { Lota::Graphics.active? },
        "origin" => -> { Lota::Graphics.origin },
        "background_color" => -> { Lota::Graphics.background_color },
        "present" => -> { Lota::Graphics.present },
        "width" => -> { Lota::Graphics.width },
        "height" => -> { Lota::Graphics.height },
        "dimensions" => -> { Lota::Graphics.dimensions },
        "color=" => -> { Lota::Graphics.color = 1, 1, 1 },
        "color" => -> { Lota::Graphics.color },
        "rectangle" => -> { Lota::Graphics.rectangle(:fill, 0, 0, 1, 1) },
        "circle" => -> { Lota::Graphics.circle(:fill, 0, 0, 1) },
        "ellipse" => -> { Lota::Graphics.ellipse(:fill, 0, 0, 1, 2) },
        "arc" => -> { Lota::Graphics.arc(:fill, 0, 0, 1, 0, 1) },
        "line" => -> { Lota::Graphics.line(0, 0, 1, 1) },
        "draw" => -> { Lota::Graphics.draw(texture) },
        "Canvas.new(msaa:)" => -> { Lota::Graphics::Canvas.new(2, 2, msaa: 2) },
        "Texture.new(name)" => -> { Lota::Graphics::Texture.new("resources/love.png") },
        "Texture.new(image data)" => -> { Lota::Graphics::Texture.new(image_data) },
        "line_width=" => -> { Lota::Graphics.line_width = 1 },
        "line_width" => -> { Lota::Graphics.line_width },
        "line_style=" => -> { Lota::Graphics.line_style = :rough },
        "line_style" => -> { Lota::Graphics.line_style },
        "capture_screenshot" => -> { Native::Graphics.capture_screenshot(-> (_image) {}) },
        "Font.new" => -> { Lota::Graphics::Font.new },
        "Font.new(size)" => -> { Lota::Graphics::Font.new(8) },
        "Font.new(data)" => -> { Lota::Graphics::Font.new(font_data) },
        "Font.new(data, size)" => -> { Lota::Graphics::Font.new(font_data, 8) },
        "Font.new(name, size)" => -> { Lota::Graphics::Font.new("resources/font.ttf", 8) },
        "ImageFont.new" => -> { Lota::Graphics::ImageFont.new("resources/font-letters-ab.png", "AB") },
        "TextBatch.new" => -> { Lota::Graphics::TextBatch.new(font, "off") },
        "font=" => -> { Lota::Graphics.font = font },
        "font" => -> { Lota::Graphics.font },
        "print" => -> { Lota::Graphics.print("off", 0, 0) },
        "printf" => -> { Lota::Graphics.printf("off", 0, 0, 100, :center) },
        "default_filter=" => -> { Lota::Graphics.default_filter = :nearest },
        "default_filter" => -> { Lota::Graphics.default_filter },
      }

      calls.each do |label, call|
        error = raised_off_the_main_thread(&call)

        assert_instance_of ThreadError, error, label
        assert_equal "Lota::Graphics runs only on the main thread", error.message, label
      end
    end

    def test_window_raises_off_the_main_thread
      calls = {
        "open" => -> { Native::Window.open },
        "set_mode" => -> { Native::Window.set_mode(360, 240, Native::WindowSettings.new) },
        "Lota::Window.set_mode" => -> { Lota::Window.set_mode(360, 240) },
        "title=" => -> { Lota::Window.title = "Elsewhere" },
        "title" => -> { Lota::Window.title },
        "set_high_dpi_allowed" => -> { Native::Window.set_high_dpi_allowed(false) },
        "display_count" => -> { Lota::Window.display_count },
        "display_name" => -> { Lota::Window.display_name(1) },
        "display_orientation" => -> { Lota::Window.display_orientation },
        "fullscreen_modes" => -> { Lota::Window.fullscreen_modes },
        "fullscreen" => -> { Lota::Window.fullscreen },
        "set_fullscreen" => -> { Lota::Window.set_fullscreen(false) },
        "close" => -> { Native::Window.close },
        "position" => -> { Lota::Window.position },
        "position=" => -> { Lota::Window.position = 0, 0 },
        "icon" => -> { Lota::Window.icon },
        "set_icon" => -> { Lota::Window.set_icon(Lota::Image::ImageData.new(2, 2)) },
        "vsync" => -> { Lota::Window.vsync },
        "vsync=" => -> { Lota::Window.vsync = 1 },
        "display_sleep_enabled?" => -> { Lota::Window.display_sleep_enabled? },
        "display_sleep_enabled=" => -> { Lota::Window.display_sleep_enabled = true },
        "focus?" => -> { Lota::Window.focus? },
        "mouse_focus?" => -> { Lota::Window.mouse_focus? },
        "visible?" => -> { Lota::Window.visible? },
        "occluded?" => -> { Lota::Window.occluded? },
        "maximized?" => -> { Lota::Window.maximized? },
        "minimized?" => -> { Lota::Window.minimized? },
        "maximize" => -> { Lota::Window.maximize },
        "minimize" => -> { Lota::Window.minimize },
        "restore" => -> { Lota::Window.restore },
        "focus" => -> { Lota::Window.focus },
        "request_attention" => -> { Lota::Window.request_attention },
        "dpi_scale" => -> { Lota::Window.dpi_scale },
        "native_dpi_scale" => -> { Lota::Window.native_dpi_scale },
        "to_pixels" => -> { Lota::Window.to_pixels(1) },
        "from_pixels" => -> { Lota::Window.from_pixels(1, 1) },
        "system_theme" => -> { Lota::Window.system_theme },
        "show_message_box" => -> { Lota::Window.show_message_box("Title", "Message") },
        "show_message_box with buttons" => -> { Lota::Window.show_message_box("Title", "Message", %w[OK]) },
      }

      calls.each do |label, call|
        error = raised_off_the_main_thread(&call)

        assert_instance_of ThreadError, error, label
        assert_equal "Lota::Window runs only on the main thread", error.message, label
      end
    end

    # Only the main thread drains the release queue (release_queue_test.rb).
    def test_draining_the_release_queue_raises_off_the_main_thread
      error = raised_off_the_main_thread { Native.drain_release_queue }

      assert_instance_of ThreadError, error
      assert_equal "Lota::Native.drain_release_queue runs only on the main thread", error.message
    end

    def test_image_and_filesystem_work_off_the_main_thread
      pixel = ::Thread.new do
        Lota::Image::ImageData.new(Lota::Filesystem.new_file_data(PNG, "clear-1.png").first).pixel(0, 0)
      end.value

      assert_equal [1.0, 1.0, 0.0, 1.0], pixel
    end
  end
end
