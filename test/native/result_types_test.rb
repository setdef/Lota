# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "public_signatures"

# The getters that return several results (rule 4 of
# doc/contributors/design/translation.md), whose signatures say how many and of
# which types, compared with what each returns from the engine. Steep lets a
# game do arithmetic on +x+ after <tt>x, y = body.position</tt> only because the
# signature says that there are two.
class ResultTypesTest < Minitest::Test
  include NativeHelper

  Graphics = Lota::Graphics
  Physics = Lota::Physics

  # What nothing here is asked for: a Video and a CompressedImageData come from
  # files, and Info's getters are Lota's.
  ELSEWHERE = %w[Lota::Graphics::Video Lota::Image::CompressedImageData Lota::Info].freeze

  def setup
    EngineHelper.open_window
    @joystick = LotaNativeTest.attach_virtual_joystick(true, "Lota test joystick")
    Lota::Event.pump
  end

  def teardown
    LotaNativeTest.detach_virtual_joystick(@joystick)
    Lota::Event.clear
  end

  def test_every_getter_returns_what_its_signature_says
    signatures = PublicSignatures.new
    receivers = modules + drawn + physical + others

    assert_empty receivers.flat_map { |receiver| signatures.wrong_getters(receiver) }
    asked = receivers.flat_map { |receiver| receiver.is_a?(Module) ? receiver : receiver.class.ancestors }.map(&:name)
    assert_empty signatures.with_getters - asked - ELSEWHERE, "No object of these was asked"
  end

  private def modules
    [Lota, Lota::Audio, Graphics, Lota::Window, Lota::Math, Lota::Mouse, Lota::System]
  end

  private def drawn
    image = Graphics::Canvas.new(8, 8)
    ranged = Graphics::Mesh.new(3, :fan).tap { |mesh| mesh.draw_range = 1, 2 }
    [
      image,
      Graphics.font,
      Graphics::Mesh.new(3, :fan),
      ranged,
      Graphics::ParticleSystem.new(image),
      Graphics::Quad.new(0, 0, 1, 1, 8, 8),
      Graphics::SpriteBatch.new(image),
      Graphics::TextBatch.new(Graphics.font, "text"),
      Graphics::Shader.new("vec4 effect(vec4 color, Image image, vec2 at, vec2 screen) { return color; }"),
]
  end

  private def physical
    @world = Physics::World.new(0, 0)
    body, other = [0, 5].map { |x| Physics::Body.new(@world, x, 0, :dynamic) }
    shapes = [
      Physics::CircleShape.new(body, 10),
      Physics::CircleShape.new(other, 10),
      Physics::EdgeShape.new(body, 0, 0, 1, 1),
      Physics::ChainShape.new(body, false, 0, 0, 1, 1, 2, 0),
]
    @world.update(1 / 60.0)
    [@world, body, *shapes, @world.contacts.first, *joints(body, other)]
  end

  private def joints(body, other)
    # A gear joins the second Bodies of its joints, so each joint has its own.
    ground = Physics::Body.new(@world, 0, 0, :static)
    axis, slide = Physics::RevoluteJoint.new(ground, body, 0, 0), Physics::PrismaticJoint.new(ground, other, 0, 0, 1, 0)
    [
      axis,
      slide,
      Physics::GearJoint.new(axis, slide),
      Physics::MotorJoint.new(body, other),
      Physics::MouseJoint.new(body, 0, 0),
      Physics::PulleyJoint.new(body, other, 0, -60, 60, -60, 0, 0, 60, 0),
      Physics::WheelJoint.new(body, other, 0, 0, 0, 1),
]
  end

  private def others
    file, = Lota::Filesystem.open_file("conf.rb", :r)
    sound = Lota::Audio::Source.new(Lota::Sound::SoundData.new(100, 8000, 16, 1))
    joystick = Lota::Joystick.joysticks.find { |found| found.name == "Lota test joystick" }
    [
      file,
      sound,
      joystick,
      Lota::Font::Rasterizer.new(12).glyph_data("a"),
      Lota::Image::ImageData.new(4, 4),
      Lota::Math::RandomGenerator.new,
]
  end
end
