# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"

# Lota::Physics::Body's methods that Lövetest does not test
# (wrap_Body.cpp): waking and sleeping, activity, the transform and
# kinematic state, spin, inertia, and the vectors and velocities of a
# Body's points, each checked by what the World then does with the Body.
class PhysicsBodyTest < Minitest::Test
  include NativeHelper

  Physics = Lota::Physics

  def setup
    EngineHelper.open_window
    Physics.meter = 30
    @world = Physics::World.new(0, 0, true)
    @body = Physics::Body.new(@world, 0, 0, :dynamic)
    Physics::CircleShape.new(@body, 5)
  end

  # w_Body_applyTorque and w_Body_applyAngularImpulse read whether to
  # wake the Body third, with luax_optboolean(L, 3, true)
  # (wrap_Body.cpp:230-246), so anything but true or false wakes it; and
  # Box2D turns a sleeping Body only when told to wake it
  # (src/libraries/box2d/b2_body.h:778-855).
  def test_torque_and_angular_impulse_wake_the_body_unless_told_not_to
    @body.awake = false
    @body.apply_torque(100, false)
    @body.apply_angular_impulse(100, false)

    refute_predicate @body, :awake?
    assert_in_delta 0, @body.angular_velocity

    @body.apply_torque(100, 1)

    assert_predicate @body, :awake?
    @body.awake = false
    @body.apply_angular_impulse(100)

    assert_predicate @body, :awake?
    assert_operator @body.angular_velocity, :>, 0
  end

  # A Body at rest sleeps after Box2D's half a second (b2_timeToSleep),
  # and setAwake wakes it, or puts it back to sleep.
  def test_awake_wakes_a_sleeping_body_and_puts_it_to_sleep
    60.times { @world.update(1 / 60.0) }

    refute_predicate @body, :awake?
    @body.awake = true

    assert_predicate @body, :awake?
    @body.awake = false

    refute_predicate @body, :awake?
  end

  # An inactive Body is out of the World's step: its velocity moves it
  # only once it is active again.
  def test_an_inactive_body_does_not_move
    @body.linear_velocity = 30, 0
    @body.active = false
    @world.update(1)

    refute_predicate @body, :active?
    assert_equal [0.0, 0.0], @body.position
    @body.active = true
    @world.update(1)

    assert_predicate @body, :active?
    assert_in_delta 30, @body.x, 0.01
  end

  def test_transform_moves_and_turns_the_body_at_once
    @body.transform = 15, -30, 0.5

    x, y, angle = @body.transform

    assert_in_delta 15, x, 0.0001
    assert_in_delta(-30, y, 0.0001)
    assert_in_delta 0.5, angle, 0.0001
    assert_in_delta 0.5, @body.angle, 0.0001
  end

  # setKinematicState sets the position, angle, and both velocities, and
  # a step then moves the Body by them.
  def test_kinematic_state_reads_back_and_drives_the_step
    @body.kinematic_state = 30, 60, 0.25, 30, 0, 1

    expected = [30, 60, 0.25, 30, 0, 1]
    @body.kinematic_state.zip(expected) { |got, want| assert_in_delta want, got, 0.0001 }
    @world.update(0.5)

    x, _, angle, = @body.kinematic_state

    assert_in_delta 45, x, 0.01
    assert_in_delta 0.75, angle, 0.01
  end

  def test_angular_velocity_damping_and_inertia_read_back_what_is_set
    @body.angular_velocity = 2
    @body.angular_damping = 0.5
    @body.inertia = 40

    assert_in_delta 2, @body.angular_velocity, 0.0001
    assert_in_delta 0.5, @body.angular_damping, 0.0001
    assert_in_delta 40, @body.inertia, 0.001
    assert_predicate @body, :custom_mass_data?
  end

  def test_angular_damping_slows_the_spin
    @body.angular_velocity = 2
    @body.angular_damping = 5
    @world.update(0.5)

    assert_operator @body.angular_velocity, :<, 1
  end

  # A Body turned a quarter turn sees the world's x axis as its own -y.
  def test_local_vector_turns_a_world_vector_into_the_body_frame
    @body.angle = Math::PI / 2
    x, y = @body.local_vector(1, 0)

    assert_in_delta 0, x, 0.0001
    assert_in_delta(-1, y, 0.0001)
  end

  # SPDX-SnippetBegin
  # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
  # SPDX-License-Identifier: Zlib
  #
  # Body:getWorldPoints and getLocalPoints leave an odd value out on the
  # stack below the pairs they push, so it comes back first and as it
  # was, never read as a number, and refuse fewer than two values with
  # luax_assert_argc's message (vendor/love/src/modules/physics/box2d/
  # Body.cpp:322-342 and 360-380, src/common/runtime.cpp:389-395).
  def test_points_return_an_odd_value_first_as_it_was
    @body.position = 10, 20

    odd, *world = @body.world_points(1, 2, 3, 4, 7)
    other, *local = @body.local_points(1, 2, :odd)

    assert_equal 7, odd
    assert_equal [11.0, 22.0, 13.0, 24.0], world.map { |value| value.round(4) }
    assert_equal :odd, other
    assert_equal [-9.0, -18.0], local.map { |value| value.round(4) }
  end

  def test_points_need_two_values
    [-> { @body.world_points }, -> { @body.local_points(1) }].each_with_index do |call, count|
      error = assert_raises(RuntimeError, &call)

      assert_equal "Incorrect number of arguments. Got [#{count}], expected at least [2]", error.message
    end
  end
  # SPDX-SnippetEnd

  # A Body spinning at a radian a second about its center moves its point
  # ten pixels to the right at ten pixels a second, down the screen.
  def test_the_velocity_of_a_point_of_a_spinning_body
    @body.angular_velocity = 1
    world_x, world_y = @body.linear_velocity_from_world_point(10, 0)
    @body.angle = Math::PI / 2
    local_x, local_y = @body.linear_velocity_from_local_point(10, 0)

    assert_in_delta 0, world_x, 0.0001
    assert_in_delta 10, world_y, 0.0001
    assert_in_delta(-10, local_x, 0.0001)
    assert_in_delta 0, local_y, 0.0001
  end

  # Body:getFixtures is Body:getShapes under LÖVE 11's name, and its
  # first use prints LÖVE's notice (wrap_Body.cpp:630-634).
  def test_fixtures_is_shapes_with_a_deprecation_notice
    output = Lota::Deprecation.output?
    EngineHelper.forget_deprecations
    Lota::Deprecation.output = true
    fixtures = nil
    out, = capture_io { fixtures = @body.fixtures }

    assert_equal @body.shapes, fixtures
    assert_match(/\ALota - Warning: .*physics_body_test\.rb:\d+: Using deprecated method Lota::Physics::Body#fixtures \(replaced by Lota::Physics::Body#shapes\)\n\z/, out)
  ensure
    capture_io { Lota::Deprecation.output = output }
  end

  def test_a_destroyed_body_raises_lovees_error
    @body.destroy

    [
      -> { @body.awake = true },
      -> { @body.active = true },
      -> { @body.transform },
      -> { @body.transform = 1, 2, 3 },
      -> { @body.kinematic_state },
      -> { @body.kinematic_state = 1, 2, 3, 4, 5, 6 },
      -> { @body.angular_velocity = 1 },
      -> { @body.angular_damping = 1 },
      -> { @body.inertia = 1 },
      -> { @body.local_vector(1, 0) },
      -> { @body.linear_velocity_from_world_point(1, 0) },
      -> { @body.linear_velocity_from_local_point(1, 0) },
    ].each do |call|
      error = assert_raises(RuntimeError, &call)

      assert_equal "Attempt to use destroyed body.", error.message
    end
  end

  def test_a_body_with_no_shape_has_none
    assert_nil Physics::Body.new(@world, 0, 0).shape
  end
end
