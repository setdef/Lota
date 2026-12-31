# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/rbs_parity"
require_relative "../../tasks/signature_sides"

# A gem whose one class a game calls and whose helper it can't reach, and
# signatures of it on either side of sig/_internal/.
module SignatureSidesExample
  LIMIT = 3
  SECRET = 4
  private_constant :SECRET

  class Drum
    attr_reader :skin
    attr_writer :pitch

    protected :skin

    def self.tuned = new

    def beat = Helper.new
    alias hit beat

    private def tighten = nil

    private def initialize_copy(_drum) = nil
  end

  Snare = Drum

  class Helper
    def self.help = nil
  end
  private_constant :Helper
end

class SignatureSidesTest < Minitest::Test
  PUBLIC = <<~RBS
    module SignatureSidesExample
      LIMIT: Integer

      class Drum
        def initialize: () -> void

        def initialize_copy: (Drum drum) -> void

        def self.tuned: () -> Drum

        def beat: () -> top

        alias hit beat

        attr_writer pitch: Integer
      end

      class Snare = Drum
    end
  RBS

  INTERNAL = <<~RBS
    module SignatureSidesExample
      SECRET: Integer

      class Drum
        @skin: String

        attr_reader skin (): String

        private def tighten: () -> nil
      end

      class Helper
        def self.help: () -> nil
      end
    end

    module OutsideTheNamespace
    end
  RBS

  def test_signatures_on_their_sides_pass
    assert_empty violations(public: PUBLIC, internal: INTERNAL)
  end

  def test_what_a_game_cannot_reach_belongs_inside
    expected = [
      "SignatureSidesExample::Drum#skin: not public in lib/, so its signature belongs in sig/_internal/",
      "SignatureSidesExample::Drum#tighten: not public in lib/, so its signature belongs in sig/_internal/",
      "SignatureSidesExample::Drum: @skin: not public in lib/, so its signature belongs in sig/_internal/",
      "SignatureSidesExample::Helper: not public in lib/, so its signature belongs in sig/_internal/",
      "SignatureSidesExample::SECRET: not public in lib/, so its signature belongs in sig/_internal/",
    ]

    assert_equal expected, violations(public: INTERNAL.sub("module SignatureSidesExample", "\\0\n  LIMIT: Integer"), internal: "")
  end

  def test_what_a_game_can_call_belongs_outside
    expected = [
      "SignatureSidesExample: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::Drum#beat: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::Drum#hit: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::Drum#pitch=: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::Drum.tuned: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::Drum: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::LIMIT: public in lib/, so its signature belongs outside sig/_internal/",
      "SignatureSidesExample::Snare: public in lib/, so its signature belongs outside sig/_internal/",
    ]

    assert_equal expected, violations(public: "", internal: PUBLIC)
  end

  private def violations(sides)
    Dir.mktmpdir do |root|
      Dir.mkdir(File.join(root, "_internal"))
      File.write(File.join(root, "public.rbs"), sides.fetch(:public))
      File.write(File.join(root, "_internal", "internal.rbs"), sides.fetch(:internal))
      SignatureSides.new(RbsParity.new(sig_dirs: [root], lib_dirs: []).environment, namespace: "SignatureSidesExample").violations
    end
  end
end
