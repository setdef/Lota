# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "../replaced_method"

module Lota
  # What Lota::Window hands the engine for what a game gives it, as LÖVE's
  # wrap_Window.cpp reads the same arguments. A stand-in takes each call, so
  # no test changes the window, fills the screen, moves or focuses a window,
  # or shows a dialog.
  class WindowArgumentsTest < Minitest::Test
    include ReplacedMethod

    SETTINGS = %i[
      fullscreentype
      fullscreen
      vsync
      msaa
      stencil
      depth
      resizable
      minwidth
      minheight
      borderless
      centered
      displayindex
      usedpiscale
      useposition
      x
      y
    ].freeze

    # A window whose settings are none of a new one's.
    WINDOW = {
      fullscreen: true,
      vsync: -1,
      msaa: 4,
      stencil: false,
      depth: true,
      resizable: true,
      minwidth: 11,
      minheight: 12,
      borderless: true,
      centered: false,
      displayindex: 2,
      usedpiscale: false,
      useposition: true,
      x: 30,
      y: 40,
    }.freeze

    def setup
      EngineHelper.open_window
      EngineHelper.forget_deprecations
    end

    # w_setMode (wrap_Window.cpp:130-151) takes WindowSettings' own defaults
    # for what a game leaves out.
    def test_set_mode_takes_a_new_windows_settings_for_what_it_is_not_given
      width, height, settings = mode_set { Lota::Window.set_mode(320, 200, nil) }

      assert_equal [320, 200], [width, height]
      assert_equal of(Native::WindowSettings.new), of(settings)
    end

    def test_set_mode_reads_each_setting
      *, settings = mode_set do
        Lota::Window.set_mode(320, 200, fullscreen: true, vsync: false, msaa: "4", stencil: false, depth: true,
          resizable: true, minwidth: 11, minheight: 12, borderless: true, centered: false, displayindex: 3,
          usedpiscale: false, x: 30, y: 40)
      end

      assert_equal of(Native::WindowSettings.new).merge(WINDOW, vsync: 0, displayindex: 2), of(settings)
    end

    # luax_intflag (src/common/runtime.cpp) takes the default for what is no
    # number.
    def test_a_setting_that_is_no_number_keeps_its_default
      *, settings = mode_set { Lota::Window.set_mode(320, 200, msaa: :many, minwidth: "wide", vsync: "on") }

      assert_equal of(Native::WindowSettings.new), of(settings)
    end

    def test_one_coordinate_places_the_window_with_the_other_at_zero
      *, left = mode_set { Lota::Window.set_mode(320, 200, x: 7) }
      *, top = mode_set { Lota::Window.set_mode(320, 200, y: 8) }

      assert_equal [[true, 7, 0], [true, 0, 8]], [left, top].map { |settings| of(settings).values_at(:useposition, :x, :y) }
    end

    # w_updateMode (wrap_Window.cpp:153-175) reads settings only when a game
    # gives some, so the window keeps its place.
    def test_update_mode_with_a_size_alone_keeps_every_setting_of_the_window
      width, height, settings = mode_set { Lota::Window.update_mode(800, "600", nil) }

      assert_equal [800, 600], [width, height]
      assert_equal of(Native::WindowSettings.new).merge(WINDOW), of(settings)
    end

    def test_update_mode_with_a_setting_keeps_the_windows_size_and_its_other_settings
      width, height, settings = mode_set { Lota::Window.update_mode(minwidth: 100) }

      assert_equal [640, 480], [width, height]
      assert_equal of(Native::WindowSettings.new).merge(WINDOW, minwidth: 100, useposition: false), of(settings)
    end

    def test_the_deprecated_display_counts_from_1
      *, settings = mode_set { capture_io { Lota::Window.update_mode(display: 2) } }

      assert_equal 1, settings.displayindex
    end

    def test_update_mode_says_where_a_deprecated_setting_was_given
      line = __LINE__ + 1
      out, = capture_io { mode_set { Lota::Window.update_mode(display: 1) } }

      assert_includes out, "Lota - Warning: #{__FILE__}:#{line}: Using deprecated field window.display "
    end

    def test_high_dpi_is_set_only_while_no_window_is_open
      given = []
      open = false
      replacing(Native::Window, :window_open?, -> { open }) do
        replacing(Native::Window, :set_high_dpi_allowed, -> (allowed) { given << [open, allowed] }) do
          [false, true].each do |now|
            open = now
            capture_io { mode_set { [true, false].each { |allowed| Lota::Window.set_mode(320, 200, highdpi: allowed) } } }
          end
        end
      end

      assert_equal [[false, true], [false, false]], given
      error = assert_raises(TypeError) { capture_io { Lota::Window.set_mode(320, 200, highdpi: 1) } }
      assert_equal "wrong argument type Integer for highdpi (expected true or false)", error.message
    end

    def test_more_arguments_than_a_mode_reads_are_refused
      {
  2 => [-> { Lota::Window.set_mode(1, 2, 3) }, -> { Lota::Window.update_mode(1, 2, 3) }],
  1 => [-> { Lota::Window.update_mode(nil, 5, vsync: 1) }],
  }.each do |count, calls|
        calls.each do |call|
          error = assert_raises(ArgumentError) { mode_set(&call) }
          assert_equal "wrong number of arguments (given more than #{count}, expected #{count})", error.message
        end
      end
    end

    # w_setPosition (wrap_Window.cpp:377-394) waits for the system unless it
    # is told not to.
    def test_the_position_waits_unless_it_is_told_not_to
      given = []
      replacing(Native::Window, :set_position, -> (*arguments) { given << arguments }) do
        Lota::Window.position = 1, 2
        Lota::Window.position = 1, 2, 1, nil
        Lota::Window.position = 1, 2, 1, false
      end

      assert_equal [[1, 2, nil, true], [1, 2, 1, true], [1, 2, 1, false]], given
      error = assert_raises(ArgumentError) { Lota::Window.position = 1, 2, 1, true, 3 }
      assert_equal "wrong number of arguments (given 5, expected 2..4)", error.message
    end

    def test_vsync_true_is_1_and_false_is_0
      given = []
      replacing(Native::Window, :set_vsync, -> (vsync) { given << vsync }) do
        [true, false, -1].each { |vsync| Lota::Window.vsync = vsync }
      end

      assert_equal [1, 0, -1], given
    end

    # w_getIcon (wrap_Window.cpp:427-432) gives the ImageData, or nil before
    # any is set.
    def test_the_icon_is_an_image_data_or_nil
      image = Lota::Image::ImageData.new(2, 3)
      replacing(Native::Window, :icon, -> {}) { assert_nil Lota::Window.icon }
      replacing(Native::Window, :icon, -> { image.__send__(:native) }) do
        assert_instance_of Lota::Image::ImageData, Lota::Window.icon
        assert_equal [2, 3], Lota::Window.icon.dimensions
      end
    end

    def test_attention_is_requested_once_unless_the_game_says_continuously
      given = []
      replacing(Native::Window, :request_attention, -> (continuous) { given << continuous }) do
        Lota::Window.request_attention
        Lota::Window.request_attention(true)
      end

      assert_equal [false, true], given
    end

    # close is deprecated (wrap_Window.cpp:781-788), and still closes.
    def test_close_closes_the_window_and_says_that_it_is_deprecated
      closed = 0
      line = __LINE__ + 2
      out, = capture_io do
        replacing(Native::Window, :close, -> { closed += 1 }) { Lota::Window.close }
      end

      assert_equal 1, closed
      assert_equal "Lota - Warning: #{__FILE__}:#{line}: Using deprecated function Lota::Window.close\n", out
    end

    # w_showMessageBox (wrap_Window.cpp:590-653) attaches the box to the
    # window unless it is told not to.
    def test_a_message_box_is_attached_to_the_window_unless_the_game_says_otherwise
      shown = message_boxes do
        Lota::Window.show_message_box("T", "M")
        Lota::Window.show_message_box("T", "M", :error, false)
        Lota::Window.show_message_box("T", "M", "warning", :yes)
        Lota::Window.show_message_box("T", "M", %w[A B])
        Lota::Window.show_message_box("T", "M", %w[A B], :info, false, enterbutton: 2, escapebutton: 1)
      end

      assert_equal [
        ["T", "M", nil, true],
        ["T", "M", :error, false],
        ["T", "M", :warning, true],
        ["T", "M", %w[A B], nil, nil, nil, true],
        ["T", "M", %w[A B], 2, 1, :info, false],
      ], shown.map { |box| box.map { |argument| name?(argument) ? argument.to_s.to_sym : argument } }
    end

    def test_a_message_box_refuses_more_arguments_than_its_form_reads
      { [:info, true, true, true] => "given 6, expected 2..5", [:info, true, true] => "given 5, expected 2..4" }.each do |arguments, counts|
        error = assert_raises(ArgumentError) { message_boxes { Lota::Window.show_message_box("T", "M", *arguments) } }
        assert_equal "wrong number of arguments (#{counts})", error.message
      end
    end

    def test_a_file_dialog_that_is_given_no_options_has_none
      data, = file_dialog { Lota::Window.show_file_dialog(:openfile) { nil } }

      assert_equal ["", "", "", "", false, false],
        [data.title, data.acceptlabel, data.cancellabel, data.defaultname, data.multiselect, data.attachtowindow]
    end

    def test_a_file_dialog_takes_each_option
      data, = file_dialog do
        Lota::Window.show_file_dialog(:savefile, title: "A", acceptlabel: "B", cancellabel: 3, defaultname: "D",
          multiselect: true, attachtowindow: false, filters: { "Text" => "txt" }) { nil }
      end

      assert_equal ["A", "B", "3", "D", true, false],
        [data.title, data.acceptlabel, data.cancellabel, data.defaultname, data.multiselect, data.attachtowindow]
    end

    def test_the_answer_of_a_file_dialog_reaches_the_callable
      answers = []
      _data, answer = file_dialog { Lota::Window.show_file_dialog(:openfile, -> (files, filter) { answers << [files, filter] }) }
      answer.call(["a"], 1, nil)

      assert_equal [[["a"], 1]], answers
    end

    def test_each_argument_that_a_file_dialog_refuses_says_why
      nothing = -> (_files) {}
      {
        -> { Lota::Window.show_file_dialog(:openfile) } =>
          [TypeError, "wrong argument type NilClass (expected an object that answers call)"],
        -> { Lota::Window.show_file_dialog(:openfile, "f") } =>
          [TypeError, "wrong argument type String (expected an object that answers call)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing) { nil } } =>
          [ArgumentError, "wrong number of arguments (given a callable and a block, expected one)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, 3) } =>
          [ArgumentError, "wrong number of arguments (given more than 2, expected 2)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, title: true) } =>
          [TypeError, "wrong argument type TrueClass for title (expected String)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, acceptlabel: :a) } =>
          [TypeError, "wrong argument type Symbol for acceptlabel (expected String)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, cancellabel: []) } =>
          [TypeError, "wrong argument type Array for cancellabel (expected String)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, defaultname: false) } =>
          [TypeError, "wrong argument type FalseClass for defaultname (expected String)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, multiselect: 1) } =>
          [TypeError, "wrong argument type Integer for multiselect (expected true or false)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, attachtowindow: "y") } =>
          [TypeError, "wrong argument type String for attachtowindow (expected true or false)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, filters: [["a", "b"]]) } =>
          [TypeError, "wrong argument type Array for filters (expected Hash)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, filters: { text: "txt" }) } =>
          [TypeError, "wrong argument type Symbol for a filter (expected String)"],
        -> { Lota::Window.show_file_dialog(:openfile, nothing, filters: { "Text" => :txt }) } =>
          [TypeError, "wrong argument type Symbol for a filter (expected String)"],
      }.each do |call, (type, message)|
        error = assert_raises(type) { file_dialog(&call) }

        assert_equal message, error.message
      end
    end

    # What the block's call of set_mode gives the engine, while the window is
    # one of WINDOW's settings at 640 by 480.
    private def mode_set
      set = nil
      window = lambda do |settings|
        WINDOW.each { |name, value| settings.public_send("#{name}=", value) }
        [640, 480]
      end
      replacing(Native::Window, :get_window, window) do
        replacing(Native::Window, :set_mode, -> (*arguments) { set = arguments }) { yield }
      end
      set
    end

    private def of(settings) = SETTINGS.to_h { |name| [name, settings.public_send(name)] }

    # The arguments of each message box that the block shows.
    private def message_boxes
      shown = []
      box = -> (*arguments) { shown << arguments }
      replacing(Native::Window, :show_message_box, box) do
        replacing(Native::Window, :show_message_box_with_buttons, box) { yield }
      end
      shown
    end

    # Whether a message box's argument is the name of its type, which the
    # engine takes as EnumName gives it.
    private def name?(argument) = argument.respond_to?(:to_sym) && %w[error warning info].include?(argument.to_s)

    # The data and the callback of the file dialog that the block shows.
    private def file_dialog
      shown = nil
      replacing(Native::Window, :show_file_dialog, -> (*arguments) { shown = arguments }) { yield }
      shown
    end
  end
end
