# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"
require_relative "callback_helper"
require_relative "engine_helper"
require_relative "fake_engine"
require "lota/cli"
require "tmpdir"

module Lota
  # What BootSequence asks of the engine as it starts a game, which is what
  # love.boot and love.init ask (vendor/love/src/modules/love/boot.lua:43-456).
  # FakeEngine answers for the engine, so these games open nothing.
  class BootEngineTest < Minitest::Test
    include CallbackHelper
    include FakeEngine

    def setup
      super
      @directory = Dir.mktmpdir("lota-boot-test")
      @output = Lota.deprecation_output?
      @load_path = $LOAD_PATH.dup
      # Turning output on, as a start does, prints each name used once.
      EngineHelper.forget_deprecations
      write("main.rb", "def Lota.boot_engine_main = true\n")
    end

    def teardown
      Lota.deprecation_output = @output
      $LOAD_PATH.replace(@load_path)
      FileUtils.remove_entry(@directory)
      super
    end

    def write(name, source)
      File.write(File.join(@directory, name), source)
    end

    # Starts the game in +game+ with Lota.conf as +conf+, and returns what
    # the engine was asked.
    def start(game = BootSequence.new(@directory), answers: {}, &conf)
      define_callback(:conf, &conf) if conf
      with_engine(answers) { game.init }
    end

    # The arguments of each call recorded as +name+.
    def asked(calls, name) = calls.filter_map { |called, *arguments| arguments if called == name }

    def test_a_game_starts_in_the_order_boot_lua_starts_one
      calls = start

      order = <<~CALLS.split
        Filesystem.open? Filesystem.open Filesystem.init Filesystem.fused= Filesystem.fused?
        Filesystem.set_source Filesystem.identity= System.open
        Graphics.set_gamma_correct Graphics.set_low_power_preferred Graphics.set_renderers
        Window.set_high_dpi_allowed Touch.set_trackpad_touch Audio.apply_bundle_category
        Audio.set_mix_with_system Audio.set_request_recording_permission
        Data.open Thread.open Timer.open Event.open Keyboard.open Joystick.open Mouse.open Touch.open
        Sound.open System.open Sensor.open Audio.open Image.open Video.open Font.open Window.open
        Graphics.open Math.open Physics.open
        title= set_mode Event.open? pump pump Timer.open? step
        Filesystem.set_android_save_external Filesystem.identity Filesystem.identity=
      CALLS
      assert_equal order, calls.map(&:first)
      assert Lota.respond_to?(:boot_engine_main), "main.rb ran"
      assert_equal @directory, $LOAD_PATH.first, "the game can require its files"
    end

    # boot.lua:136-148 and 442: the folder's name until conf.rb has run,
    # and then t.identity, or the name the filesystem has.
    def test_the_game_saves_under_its_folders_name_and_then_under_the_one_conf_names
      name = BootSequence.folder_identity(@directory)

      assert_equal [[[name, true]], [["saved", false]]], asked(start, "Filesystem.identity=")

      calls = start { |t| t.identity, t.appendidentity = "mine", true }

      assert_equal [[[name, true]], [["mine", true]]], asked(calls, "Filesystem.identity=")
    end

    def test_the_settings_reach_the_engine
      calls = start do |t|
        t.graphics.gammacorrect = true
        t.graphics.lowpower = true
        t.graphics.renderers = [:opengl]
        t.highdpi = true
        t.trackpadtouch = true
        t.audio.mixwithsystem = false
        t.audio.mic = true
        t.externalstorage = true
      end

      {
        "Graphics.set_gamma_correct" => true,
        "Graphics.set_low_power_preferred" => true,
        "Graphics.set_renderers" => ["opengl"],
        "Window.set_high_dpi_allowed" => true,
        "Touch.set_trackpad_touch" => true,
        "Audio.set_mix_with_system" => false,
        "Audio.set_request_recording_permission" => true,
        "Filesystem.set_android_save_external" => true,
      }.each { |name, value| assert_equal [[value]], asked(calls, name), name }
    end

    # boot.lua:267-345 reads a table that conf.lua replaced as no setting.
    def test_settings_of_graphics_and_audio_that_are_no_settings_set_nothing
      calls = start { |t| t.graphics, t.audio = false, false }

      assert_equal [[false]], asked(calls, "Graphics.set_gamma_correct")
      assert_empty asked(calls, "Graphics.set_low_power_preferred")
      assert_empty asked(calls, "Audio.set_mix_with_system")
      assert_equal [[false]], asked(calls, "Audio.set_request_recording_permission")
    end

    # boot.lua:271-274
    def test_t_gammacorrect_wins_over_t_graphics_gammacorrect_and_is_marked_deprecated
      calls = nil
      out, = capture_io do
        calls = start do |t|
          t.graphics.gammacorrect = true
          t.gammacorrect = false
        end
      end

      assert_equal [[false]], asked(calls, "Graphics.set_gamma_correct")
      assert_equal "Lota - Warning: Using deprecated field t.gammacorrect in Lota.conf (replaced by t.graphics.gammacorrect)\n", out
    end

    def test_a_module_that_the_settings_turn_off_stays_closed
      calls = start(answers: { "Event.open?" => false, "Timer.open?" => false }) { |t| t.modules.physics = false }
      names = calls.map(&:first)

      assert_includes names, "Math.open"
      refute_includes names, "Physics.open"
      refute_includes names, "pump"
      refute_includes names, "step"
    end

    def test_what_opening_the_audio_module_says_is_printed
      out, = capture_io { start(answers: { "Audio.open" => ["no playback device"] }) }

      assert_equal "no playback device\n", out
    end

    # boot.lua:90-96
    def test_a_fused_game_prints_no_deprecation_notice
      start(answers: { "Filesystem.fused?" => true })

      refute_predicate Lota, :deprecation_output?

      start

      assert_predicate Lota, :deprecation_output?
    end

    # boot.lua:156-170: the usage, and nogame.lua.
    def test_with_no_game_the_usage_is_printed_and_the_no_game_screen_shows
      shown = 0
      calls = nil
      out, = capture_io do
        replacing(NoGame, :call, -> { shown += 1 }) { calls = start(BootSequence.new(nil)) }
      end

      assert_equal [1, "#{CLI.usage}\n"], [shown, out]
      assert_empty asked(calls, "Filesystem.set_source")
      assert_equal [["lota", true], ["saved", false]], asked(calls, "Filesystem.identity=").map(&:first)
    end

    # boot.lua:123-127 and 456.
    def test_a_path_that_cannot_be_mounted_is_reported_once_the_window_is_open
      missing = File.join(@directory, "gone")
      File.write(file = File.join(@directory, "notes.txt"), "no archive")

      [missing, file].each do |path|
        shown = 0
        error = nil
        calls = nil
        capture_io do
          replacing(NoGame, :call, -> { shown += 1 }) do
            calls = with_engine("Filesystem.source" => "") do
              error = assert_raises(RuntimeError) { BootSequence.new(path).init }
            end
          end
        end

        assert_equal "Cannot load game at path '#{path}'.\nMake sure a folder exists at the specified path.", error.message
        assert_equal 1, shown
        assert_includes calls.map(&:first), "set_mode"
        refute_includes $LOAD_PATH, path
      end
    end

    def test_a_folder_is_a_game_whether_or_not_the_filesystem_mounted_it
      start(answers: { "Filesystem.source" => "" })

      assert Lota.respond_to?(:boot_engine_main), "main.rb ran"
    end

    def test_a_game_in_one_file_runs_from_where_it_is_unpacked
      File.write(archive = File.join(@directory, "game.lota"), "an archive")
      unpacked = File.join(@directory, "unpacked")
      Dir.mkdir(unpacked)
      write("unpacked/main.rb", "def Lota.boot_engine_unpacked = true\n")
      cache = nil
      game = ::Object.new
      game.define_singleton_method(:unpack) { |into| (cache = into) && unpacked }

      replacing(Archive, :cache_directory, -> (os, _env, home) { "#{home}/#{os}" }) do
        replacing(Archive, :new, -> (path) { game if path == archive }) { start(BootSequence.new(archive)) }
      end

      assert_equal "/home/player/Linux", cache
      assert Lota.respond_to?(:boot_engine_unpacked), "main.rb ran"
    end

    # boot.lua:152-154 and 453-454.
    def test_a_folder_without_code_is_an_error_that_names_the_file_to_add
      File.delete(File.join(@directory, "main.rb"))
      menu = File.join(@directory, "menu.rb")

      { @directory => "main.rb", menu => "menu.rb" }.each do |path, name|
        error = assert_raises(RuntimeError) { start(BootSequence.new(nil, [path])) }

        assert_equal "No code to run at #{path}\nYour game might be packaged incorrectly.\n" \
          "Make sure #{name} is at the top level of the zip or folder.", error.message
      end

      write("conf.rb", "")
      start
    end

    # boot.lua:253-259 and 395-396: the error waits for the modules, and
    # the window it would be shown in is the handler's to open.
    def test_an_error_in_conf_is_raised_once_the_modules_are_open
      define_callback(:conf) { |_| raise ArgumentError, "bad conf" }
      error = nil
      calls = with_engine { error = assert_raises(ArgumentError) { BootSequence.new(@directory).init } }
      names = calls.map(&:first)

      assert_equal "bad conf", error.message
      assert_includes names, "Physics.open"
      refute_includes names, "set_mode"
    end

    # The message LÖVE warns a game of another version with (boot.lua:383-389).
    def warning(version)
      "This game indicates it was made for version '#{version}' of LOVE.\n" \
        "It may not be compatible with the running version (#{Native::VERSION})."
    end

    def test_a_game_made_for_another_version_is_warned_about
      { nil => "nil", "0.1" => "0.1", 0.1 + 0.2 => "0.3" }.each do |version, written|
        calls = nil
        out, = capture_io { calls = start { |t| t.version = version } }

        assert_equal "#{warning(written)}\n", out, version.inspect
        assert_equal [["Compatibility Warning", warning(written), "warning"]], asked(calls, "Window.show_message_box")
      end
    end

    def test_the_warning_of_another_version_shows_no_dialog_without_a_window
      calls = nil
      out, = capture_io { calls = start(answers: { "Window.open?" => false }) { |t| t.version = "0.1" } }

      assert_equal "#{warning('0.1')}\n", out
      assert_empty asked(calls, "Window.show_message_box")
    end

    def test_a_game_made_for_this_version_is_not_warned_about
      calls = nil
      out, = capture_io { calls = start }

      assert_empty out
      assert_empty asked(calls, "Window.show_message_box")
    end

    # An app that checks itself has no player to show a window or a dialog.
    def test_an_app_that_checks_itself_opens_no_window_and_shows_no_dialog
      calls = nil
      capture_io do
        calls = start(BootSequence.new(@directory, [LoadCheck::ARGUMENT, "level"], fused: true)) { |t| t.version = "0.1" }
      end

      assert_empty asked(calls, "set_mode")
      assert_empty asked(calls, "Window.show_message_box")
    end

    # Only a fused app reads the argument, and only as its first.
    def test_any_other_game_opens_its_window
      [
        BootSequence.new(@directory, [], fused: true),
        BootSequence.new(@directory, ["level", LoadCheck::ARGUMENT], fused: true),
        BootSequence.new(@directory, [LoadCheck::ARGUMENT]),
      ].each { |game| assert_equal 1, asked(start(game), "set_mode").size }
    end

    # boot.lua:398
    def test_a_game_that_wants_no_window_gets_none
      assert_empty asked(start { |t| t.window = false }, "set_mode")
      assert_empty asked(start { |t| t.modules.window = false }, "set_mode")
    end

    # boot.lua:399-403
    def test_an_icon_needs_the_image_module_and_is_set_before_the_title
      icon = -> (t) { t.window.icon = "icon.png" }
      replacing(Lota, :image, -> { nil }) do
        error = assert_raises(RuntimeError) { start(&icon) }
        assert_equal "If an icon is set in Lota.conf, Lota::Image must be loaded.", error.message
      end

      replacing(Lota, :image, -> { Lota::Image }) do
        replacing(Lota::Image::ImageData, :new, -> (name) { "picture of #{name}" }) do
          calls = start(&icon)

          assert_equal [["picture of icon.png"]], asked(calls, "set_icon")
          assert_operator calls.map(&:first).index("set_icon"), :<, calls.map(&:first).index("title=")
        end
      end
    end
  end
end
