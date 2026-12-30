# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "minitest"
require_relative "../engine_helper"
require_relative "lovetest_skips"

# Lövetest, LÖVE's own test suite (vendor/love/testing), translated to Ruby
# by the rules of doc/contributors/design/translation.md. Each translated test
# runs in a real window, as Lövetest does, and compares what Lota draws
# with the images LÖVE drew.
module Lovetest
  # LÖVE's expected images (vendor/love/testing/output/expected).
  EXPECTED = File.expand_path("../../vendor/love/testing/output/expected", __dir__)

  # SPDX-SnippetBegin
  # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
  # SPDX-License-Identifier: Zlib
  #
  # The resources Lövetest's tests read (vendor/love/testing/resources).
  RESOURCES = File.expand_path("../../vendor/love/testing/resources", __dir__)

  class << self
    # The font Lövetest's love.load makes, which its text tests draw in:
    # its Lua global Font.
    attr_reader :font

    # Lövetest's Lua global TextCommand (vendor/love/testing/main.lua:
    # 55 and 138): the line its love.draw prints first, the command the
    # tests run with, "--all" unless a test sets it.
    attr_writer :text_command

    # Lövetest's Lua global TextRun (classes/TestSuite.lua:79): the line
    # its love.draw prints second, the name of the test that runs.
    attr_writer :text_run

    def text_command = @text_command ||= "--all"

    def text_run = @text_run ||= ""

    # The logo Lövetest's love.load makes, which its draw test draws: its
    # Lua global Logo, a texture and a quad of all of it.
    attr_reader :logo
  end

  # Lövetest's Logo table (vendor/love/testing/main.lua:50-54): its
  # texture and img fields, a record of two, as rule 28 makes a table
  # with named fields.
  Logo = Data.define(:texture, :img)

  # The graphics settings that Lövetest's love.load changes, and the font,
  # which its tests change.
  Settings = Data.define(:default_filter, :line_style, :line_width, :font) do
    def self.now = new(**members.to_h { |name| [name, Lota::Graphics.public_send(name)] })

    def set = to_h.each { |name, value| Lota::Graphics.public_send(:"#{name}=", value) }
  end

  # Translated to Ruby from the graphics settings Lövetest's love.load
  # makes before any test runs (vendor/love/testing/main.lua:46-57). There
  # love.load runs once. Here Lövetest's tests share a process with Lota's,
  # which start with LÖVE's settings, so each test makes them, and once it
  # ends sets the Settings from before, which this returns.
  # setDefaultFilter becomes a writer of several values
  # (rule 6), and newFont Font.new (rule 2), with the hinting a symbol
  # (rule 9). Lövetest reads resources/ from its own folder, which LÖVE's
  # filesystem searches; each of Lota's runners, test/lovetest and
  # test/lovetest/game, has a resources/ beside its conf.rb that links to
  # Lövetest's. updateMode (lines 39-43) has no translation
  # yet: it asks for the 360 by 240 resizable, centered window that
  # test/lovetest/conf.rb already opens. newImage and newQuad, for the
  # logo, become Image.new and Quad.new (rule 2).
  def self.load
    return unless Lota.window && Lota.graphics

    found = Settings.now
    Lota::Graphics.default_filter = :nearest, :nearest
    Lota::Graphics.line_style = :rough
    Lota::Graphics.line_width = 1
    @logo ||= new_logo
    @font ||= Lota::Graphics::Font.new("resources/font.ttf", 8, :normal)
    found
  end

  private_class_method def self.new_logo
    texture = Lota::Graphics::Image.new("resources/love.png")
    Logo.new(texture, Lota::Graphics::Quad.new(0, 0, 64, 64, texture))
  end

  # Translated to Ruby from Lövetest's love.draw (vendor/love/testing/main.lua:
  # 179-188), which draws a little logo and the two lines of text that name
  # the run, as the screen the screenshot test compares. A frame of love.run
  # (vendor/love/src/modules/love/callbacks.lua:192-198) resets the
  # transformation and clears the screen to the background color before it
  # draws, so draw_frame does, when the graphics are active. The font
  # Lövetest's draw sets stays set in Lövetest, where every test starts after
  # a frame drawn with it; here the translation puts the state back, so the
  # tests of a process that waits for frames in some of them and not in
  # others do not depend on the order Minitest runs them in. setFont becomes
  # a writer (rule 5), and the whole state is saved and restored by push and
  # pop, with push's block (rule 11).
  def self.draw
    return unless @logo

    Lota::Graphics.push(:all) do
      lw = (Lota::Graphics.width - 128) / 2.0
      lh = (Lota::Graphics.height - 128) / 2.0
      Lota::Graphics.draw(@logo.texture, @logo.img, lw, lh, 0, 2, 2)
      Lota::Graphics.font = @font
      Lota::Graphics.print(text_command, 4, 12, 0, 2, 2)
      Lota::Graphics.print(text_run, 4, 32, 0, 2, 2)
    end
  end

  # What love.run does before it presents a frame: when the graphics are
  # active, resets the transformation, clears to the background color, and
  # draws.
  def self.draw_frame
    return unless Lota::Graphics.active?

    Lota::Graphics.origin
    Lota::Graphics.clear(*Lota::Graphics.background_color)
    draw
  end

  # Lövetest's GITHUB_RUNNER (vendor/love/testing/main.lua:86-111): true
  # when the tests run on a GitHub Actions runner, which LÖVE's own CI
  # says with --isRunner (vendor/love/.github/workflows/main.yml) and
  # GitHub says to Lota's with GITHUB_ACTIONS.
  GITHUB_RUNNER = LovetestSkips.github_runner?(ENV)

  # Whether the tests' OpenAL Soft records from the null device, as on a
  # GitHub runner on Linux (test/test_audio.rb). Elsewhere it can't record,
  # and Lövetest's recording test skips.
  RECORDS = TestAudio.records?(ENV)

  # Lövetest's love.test.windowmode (vendor/love/testing/classes/
  # TestSuite.lua:25): whether the tests run with a window, which they
  # always do in Lota, as in Lövetest unless it is told otherwise.
  WINDOWMODE = true

  # Lövetest's TestMethod:isOS (vendor/love/testing/classes/TestMethod.lua:
  # 406-416): whether any of +names+ is this system's name as
  # love.system.getOS gives it ("OS X", "Windows", "Linux", "Android", or
  # "iOS").
  def self.os?(*names)
    names.include?(Lota::System.os)
  end

  # The resource file +name+, as the FileData LÖVE reads a resource into.
  def self.resource(name)
    Lota::Filesystem.new_file_data(File.binread(File.join(RESOURCES, name)), name).first
  end

  # Translated to Ruby from Lövetest's TestMethod
  # (vendor/love/testing/classes/TestMethod.lua): the fields a graphics
  # test reads (lines 10-50), assertNotNil (lines 249-263), and
  # compareImg (lines 266-356). Lua's assertEquals becomes Minitest's
  # assert_equal, with the same message, and assertNotEquals, which
  # assertNotNil calls (lines 114-123), refute_equal.
  # compareImg also collects the differing pixels, saves the actual image,
  # and draws a picture of the differences for Lövetest's HTML report
  # (lines 326-353). That reporting is left out: Minitest reports the
  # first failing pixel itself, where Lövetest records every one, and the
  # test fails in both on the same images.
  class TestMethod < Minitest::Test
    # Run in the main thread, where Lota::Graphics runs.
    def setup
      EngineHelper.open_window
      @deprecation_notices = EngineHelper.hide_deprecation_notices if hide_deprecation_notices?
      @settings_found = Lovetest.load
      Lovetest.text_run = "love.#{self.class.name.to_s.delete_suffix('Test').downcase}.#{lovetest_method}"
      @rgba_tolerance = 0
      @pixel_tolerance = 0
      @imgs = 1
    end

    # Whether the test runs with the drawing of deprecation notices off, so
    # that a frame it compares with an expected image has none over it,
    # which a notice marked up to 20 seconds before would put there
    # (graphics/Deprecations.cpp:41-130). The tests of whether the output is
    # on say no.
    def hide_deprecation_notices? = true

    # Lövetest runs each test in a frame of its own, from love.update
    # (vendor/love/testing/main.lua:172-182), and love.run resets the
    # transformation as soon as love.update returns, to draw the frame
    # (vendor/love/src/modules/love/callbacks.lua:192-196). So what a test
    # translated or scaled ends with it, here as in Lövetest, and the next
    # test starts at the origin, whether it is Lövetest's or not. Lövetest
    # also collects garbage after each test, "to save having to :release()
    # anything we made in the last test" (classes/TestSuite.lua:109-110),
    # and Ruby's collector does the same here, though, scanning the stack
    # conservatively, it may keep an object a word on the stack still
    # names, so a test that leaves a File open closes it itself
    # (tests/filesystem.rb, test_open_file). Lövetest's love.draw also sets
    # its font after every test, and Lovetest.draw restores the state around
    # that, so the teardown puts back the font the test found, with
    # what else Lovetest.load and the test set. Otherwise
    # test_font would leave an image font of the letters ABCD set, which
    # draws nothing of other text.
    def teardown
      EngineHelper.show_deprecation_notices(@deprecation_notices)
      Lota::Graphics.origin if Lota.graphics
      @settings_found&.set
      GC.start
    end

    # Fails a test that ran to its end without asserting anything, as
    # evaluateTest does: a test with no asserts fails, "no asserts
    # defined" (lines 467 and 486-487), so a test that silently stops
    # checking anything is noticed. A test that skipped or already failed
    # keeps its own result, as a skipped test does in Lövetest (lines
    # 454-461).
    #
    # A test of Lövetest's (test/lovetest/tests) must also skip only where
    # Lövetest skips it, and wherever it does (LovetestSkips.verdict): a
    # skip Lövetest does not make fails in its place, and so does a test
    # that ran where Lövetest skips it.
    def after_teardown
      super
      check_lovetest_skip
      flunk("no asserts defined") if assertions.zero? && failures.empty?
    end

    # The translated tests (test/lovetest/tests).
    TESTS = File.expand_path("tests", __dir__)

    # Lövetest's name for the test this translates, as
    # love.test.audio.RecordingDevice, found by its file, which is named
    # for its module, and its method's name (LovetestLua::Test#method_name);
    # nil for a test outside test/lovetest/tests.
    def lovetest_name
      file, = method(name).source_location
      return unless File.dirname(File.expand_path(file)) == TESTS

      module_name = File.basename(file, ".rb").then { |base| (base == "lota") ? "love" : base }
      test = LovetestLua.tests.find { |each| each.module_name == module_name && each.method_name == name }
      test&.to_s || "#{name}, in #{File.basename(file)}, which translates no test of Lövetest's"
    end

    private def check_lovetest_skip
      test = lovetest_name
      return if test.nil? || !(failures.empty? || skipped?)

      problem = LovetestSkips.verdict(test, skipped? ? failure.message : nil)
      return unless problem

      failures.clear
      flunk(problem)
    end

    # The types whose tests Lövetest names by the type, capitalized as it
    # is, where it names the rest by a function (love.test.graphics.Quad and
    # love.test.graphics.newQuad); a test class lists its module's.
    TYPES = [].freeze

    # The Lövetest method this test translates: test_clear translates
    # love.test.graphics.clear, test_set_color, named by rule 13,
    # translates love.test.graphics.setColor, and test_sprite_batch, of a
    # type in TYPES, love.test.graphics.SpriteBatch.
    def lovetest_method
      method = name.delete_prefix("test_").gsub(/_([a-z])/) { Regexp.last_match(1).upcase }
      type = method.sub(/\A[a-z]/, &:upcase)
      self.class::TYPES.include?(type) ? type : method
    end

    # Lets +frames+ frames go by, as waitFrames (lines 389-391) yields to
    # love.run for each: each handles the queued events, draws Lövetest's
    # screen, and shows the window, as a frame of Lota.run does.
    def wait_frames(frames)
      frames.times do
        Lota::Event.pump
        Lovetest.draw_frame
        Lota::Graphics.present
      end
    end

    # Lets +seconds+ go by, as waitSeconds (lines 398-403) yields to
    # love.run until Lota::Timer.time has passed them, a frame at a time
    # as wait_frames lets one go by.
    def wait_seconds(seconds)
      start = Lota::Timer.time
      wait_frames(1) while Lota::Timer.time < start + seconds
    end

    # Asserts that +value+ is true, as assertTrue does (lines 79-88): true
    # itself, not merely truthy.
    def assert_true(value, label = nil)
      assert_equal(true, value, label)
    end

    # Asserts that +value+ is false, as assertFalse does (lines 96-105):
    # false itself, not merely falsy.
    def assert_false(value, label = nil)
      assert_equal(false, value, label)
    end

    # Asserts that +value+ is not nil. An +err+, which Lövetest's tests pass
    # with the message of an error they caught, always fails the test, as
    # it does in Lövetest.
    def assert_not_nil(value, err = nil)
      refute_equal(nil, value, "check not nil")
      flunk(err) unless err.nil?
    end

    # Asserts that the pair +actual+ equals the pair +expected+, as
    # assertCoords does (lines 228-245): each number equal to its own, an
    # Integer to a Float of the same value, as Lua's == compares them.
    def assert_coords(expected, actual, label = nil)
      assert_equal(expected.first(2), actual.first(2), label)
    end

    # Asserts that +obj+ is one of LÖVE's objects, as assertObject does
    # (lines 211-223): not nil, an object of the engine's, which Lua calls
    # userdata and Lota makes a Lota::Object, and one with a type, which
    # obj:type() gives in Lua and obj.object_type in Ruby, on every object,
    # those with getType among them (rule 16 of
    # doc/contributors/design/translation.md).
    def assert_object(obj)
      assert_not_nil(obj)
      assert_equal(true, obj.is_a?(Lota::Object), "check is userdata")
      refute_equal(nil, obj.object_type, "check has :type()") unless obj.nil?
    end

    # Compares +imgdata+ with LÖVE's expected image, pixel by pixel, with a
    # tolerance of @rgba_tolerance 8-bit steps in each component and
    # @pixel_tolerance pixels in any direction.
    def compare_img(imgdata)
      expected_path = File.join(EXPECTED, "love.test.graphics.#{lovetest_method}-#{@imgs}.png")
      begin
        expected = Lota::Image::ImageData.new(Lota::Filesystem.new_file_data(File.binread(expected_path),
          File.basename(expected_path)).first)
      rescue => e
        return assert_equal(true, false, e.message)
      end
      iw = imgdata.width - 1
      ih = imgdata.height - 1
      # Lua's 1/255 divides as floats; Ruby's would divide as integers.
      rgba_tolerance = @rgba_tolerance * (1.0 / 255)

      # for each pixel, compare the expected vs the actual pixel data
      # by default rgba_tolerance is 0
      (0..iw).each do |ix|
        (0..ih).each do |iy|
          ir, ig, ib, ia = imgdata.pixel(ix, iy)
          points = [
            expected.pixel(ix, iy),
          ]
          if @pixel_tolerance > 0
            points << expected.pixel(ix - 1, iy + 1) if ix > 0 && iy < ih - 1
            points << expected.pixel(ix - 1, iy) if ix > 0
            points << expected.pixel(ix - 1, iy - 1) if ix > 0 && iy > 0
            points << expected.pixel(ix, iy + 1) if iy < ih - 1
            points << expected.pixel(ix, iy - 1) if iy > 0
            points << expected.pixel(ix + 1, iy + 1) if ix < iw - 1 && iy < ih - 1
            points << expected.pixel(ix + 1, iy) if ix < iw - 1
            points << expected.pixel(ix + 1, iy - 1) if ix < iw - 1 && iy > 0
          end
          has_match_r = false
          has_match_g = false
          has_match_b = false
          has_match_a = false
          points.each do |epoint|
            has_match_r = true if ir >= epoint[0] - rgba_tolerance && ir <= epoint[0] + rgba_tolerance
            has_match_g = true if ig >= epoint[1] - rgba_tolerance && ig <= epoint[1] + rgba_tolerance
            has_match_b = true if ib >= epoint[2] - rgba_tolerance && ib <= epoint[2] + rgba_tolerance
            has_match_a = true if ia >= epoint[3] - rgba_tolerance && ia <= epoint[3] + rgba_tolerance
          end
          matching = has_match_r && has_match_g && has_match_b && has_match_a
          ymatch = ""
          nmatch = ""
          if has_match_r then ymatch += "r" else nmatch += "r" end
          if has_match_g then ymatch += "g" else nmatch += "g" end
          if has_match_b then ymatch += "b" else nmatch += "b" end
          if has_match_a then ymatch += "a" else nmatch += "a" end
          pixel = "#{ir},#{ig},#{ib},#{ia}"
          assert_equal(true, matching, "compare image pixel (#{pixel}) at #{ix},#{iy}, matching = #{ymatch}, " \
            "not matching = #{nmatch} (#{lovetest_method}-#{@imgs})")
        end
      end
      @imgs += 1
    end
  end
  # SPDX-SnippetEnd
end
