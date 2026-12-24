# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# A nil where LÖVE reads a number with a default, by luaL_optnumber and its
# like, gets that default, as an argument left out does (rule 46 of
# doc/contributors/design/translation.md). Here are those Lota refused, each
# with LÖVE's default, but Lota::Event.pump's timeout and
# Lota::System.vibrate's seconds, which show nothing to check.
class DefaultedNilTest < Minitest::Test
  Physics = Lota::Physics

  def setup
    EngineHelper.open_window
  end

  # w_newWorld and w_newBody (wrap_Physics.cpp:53-83): no gravity, sleeping
  # allowed, and a Body at the origin.
  def test_a_world_and_a_body_take_nil_for_their_numbers
    world = Physics::World.new(nil, nil, nil)
    body = Physics::Body.new(world, nil, nil)

    assert_equal [0.0, 0.0], world.gravity
    assert_predicate world, :sleeping_allowed?
    assert_equal [0.0, 0.0], body.position
  end

  # w_newRectangleBody (lines 109-133): no angle.
  def test_a_rectangle_body_takes_nil_for_its_angle
    world = Physics::World.new(0, 0)
    _body, omitted = Physics.new_rectangle_body(world, :static, 0, 0, 4, 2)
    _other, written = Physics.new_rectangle_body(world, :static, 0, 0, 4, 2, nil)

    assert_equal omitted.points, written.points
  end

  # w_newPulleyJoint and w_newGearJoint: a ratio of 1, and bodies that
  # collide for a pulley and not for gears.
  def test_a_pulley_and_gears_take_nil_for_their_ratio_and_collision
    world = Physics::World.new(0, 0)
    ground, one, two = [:static, :dynamic, :dynamic].map { |type| Physics::Body.new(world, 0, 0, type) }
    pulley = Physics::PulleyJoint.new(one, two, 0, 0, 5, 0, 0, 5, 5, 5, nil, nil)
    first = Physics::RevoluteJoint.new(ground, one, 0, 0)
    second = Physics::RevoluteJoint.new(ground, two, 0, 0)
    gears = Physics::GearJoint.new(first, second, nil, nil)

    assert_equal [1.0, 1.0], [pulley.ratio, gears.ratio]
    assert_equal [true, false], [pulley.collide_connected, gears.collide_connected]
  end

  # w_scale: a factor of 1, and the vertical one the horizontal.
  def test_scale_takes_nil_for_its_factors
    Lota::Graphics.push do
      Lota::Graphics.origin
      Lota::Graphics.scale(nil, nil)

      assert_equal [3.0, 5.0], Lota::Graphics.transform_point(3, 5)
      Lota::Graphics.scale(2, nil)

      assert_equal [6.0, 10.0], Lota::Graphics.transform_point(3, 5)
    end
  end

  # w_newQueueableSource: no count of buffers, which LÖVE makes 8.
  def test_a_queueable_source_takes_nil_for_its_buffers
    omitted = Lota::Audio::QueueableSource.new(44_100, 16, 1)
    written = Lota::Audio::QueueableSource.new(44_100, 16, 1, nil)

    assert_equal omitted.free_buffer_count, written.free_buffer_count
  end

  # w_Data_getString: from the start.
  def test_a_datas_string_takes_nil_for_its_offset
    assert_equal "love", Lota::Data::ByteData.new("love").string(nil)
  end

  # w_File_setBuffer: a size of 0.
  def test_a_files_buffer_takes_nil_for_its_size
    file = Lota::Filesystem.open_file("defaulted.txt", :w).first
    file.set_buffer(:full, nil)

    assert_equal [:full, 0], file.buffer
  ensure
    file&.close
    Lota::Filesystem.remove("defaulted.txt")
  end

  # w_ImageData_paste: the whole source, from its corner.
  def test_paste_takes_nil_for_the_part_of_the_source
    source = Lota::Image::ImageData.new(2, 2)
    source.pixel = 1, 1, 1, 0, 0, 1
    pasted = Lota::Image::ImageData.new(2, 2)
    pasted.paste(source, 0, 0, nil, nil, nil, nil)

    assert_equal source.string, pasted.string
  end

  # w_BezierCurve_insertControlPoint: an index of -1, before the last.
  def test_a_curve_takes_nil_for_where_a_point_goes
    curve = Lota::Math::BezierCurve.new(0, 0, 1, 1)
    curve.insert_control_point(2, 3, nil)

    assert_equal [2.0, 3.0], curve.control_point(2)
  end

  # w_BezierCurve_rotate and w_BezierCurve_scale: about the origin.
  def test_a_curve_takes_nil_for_the_point_it_turns_and_grows_about
    omitted, written = Array.new(2) { Lota::Math::BezierCurve.new(1, 0, 2, 0) }
    omitted.rotate(1)
    omitted.scale(2)
    written.rotate(1, nil, nil)
    written.scale(2, nil, nil)

    assert_equal [1, 2].map { |index| omitted.control_point(index) }, [1, 2].map { |index| written.control_point(index) }
  end

  # w_BezierCurve_render and w_BezierCurve_renderSegment: 5 steps of halving.
  def test_a_curve_takes_nil_for_its_accuracy
    curve = Lota::Math::BezierCurve.new(0, 0, 1, 1, 2, 0)

    assert_equal curve.render, curve.render(nil)
    assert_equal curve.render_segment(0, 0.5), curve.render_segment(0, 0.5, nil)
  end

  # w_SoundData_copyFrom and w_SoundData_slice: to the start, and to the end.
  def test_sound_data_takes_nil_for_where_and_how_much
    source = Lota::Sound::SoundData.new(4, 44_100, 16, 1)
    source.sample = 0, 0.5
    copy = Lota::Sound::SoundData.new(4, 44_100, 16, 1)
    copy.copy_from(source, 0, 4, nil)

    assert_in_delta 0.5, copy.sample(0), 0.001
    assert_equal 3, source.slice(1, nil).sample_count
  end
end
