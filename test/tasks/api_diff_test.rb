# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/api_diff"

# ApiDiff compares Lota's public API, as sig/ declares it, between two
# trees of signatures. The recorded pairs in fixtures/api_diff are sig/
# files as two of Lota's releases had them, and as trunk had them after.
class ApiDiffTest < Minitest::Test
  include TreeHelper

  FIXTURES = File.expand_path("fixtures/api_diff", __dir__)

  def recorded(name)
    ApiDiff.new(File.join(FIXTURES, name, "before"), File.join(FIXTURES, name, "after"))
  end

  # The ApiDiff of one file of signatures, +before+ and +after+.
  def compare(before, after)
    in_tree do |root|
      write(root, "before/lota.rbs", before)
      write(root, "after/lota.rbs", after)
      ApiDiff.new(File.join(root, "before"), File.join(root, "after"))
    end
  end

  # 0.3.0 renamed Lota::Sensor.get_name to name, and said so with a
  # Breaking: entry.
  def test_a_removed_method_is_a_break
    sensor = recorded("sensor")

    assert_equal ["removed Lota::Sensor.get_name: (::Symbol | ::String sensor_type) -> ::String"], sensor.breaks.map(&:to_s)
    assert_includes sensor.added, "Lota::Sensor.name"
  end

  # What a game can't reach is no part of the API, so nobody has to account
  # for a change to it. A method that moves there is gone for a game.
  def test_the_signatures_of_internal_code_are_left_out
    in_tree do |root|
      write(root, "before/lota.rbs", "module Lota\n  def self.step: () -> Float\nend\n")
      write(root, "before/_internal/lota.rbs", "module Lota\n  def self.tick: () -> Float\nend\n")
      write(root, "after/lota.rbs", "module Lota\nend\n")
      write(root, "after/_internal/lota/clock.rbs", "module Lota\n  def self.step: () -> Float\nend\n")
      diff = ApiDiff.new(File.join(root, "before"), File.join(root, "after"))

      assert_equal ["removed Lota.step: () -> ::Float"], diff.breaks.map(&:to_s)
      assert_empty diff.added
    end
  end

  # After 0.3.1, play, stop, and pause took several Sources or an Array,
  # which widens what each accepts, but pause with no Source was declared
  # to return nil as well as the Array it always returns.
  def test_widened_parameters_are_kept_and_a_widened_return_is_a_change
    audio = recorded("audio")

    assert_equal 1, audio.breaks.size, audio.breaks.join("\n")
    assert_match(/\Achanged Lota::Audio\.pause: \(\) -> ::Array\[(::Lota::Audio::)?Source\] is no longer accepted/, audio.breaks.first.to_s)
  end

  # After 0.3.1 each Shape.new also took the deprecated forms without a
  # Body, which widens the first argument and turns required ones into a
  # rest; Fixture is new.
  def test_a_required_argument_that_becomes_part_of_a_wider_rest_is_kept
    shape = recorded("shape")

    assert_empty shape.breaks
    assert_includes shape.added, "Lota::Physics::Fixture"
  end

  # After 0.3.1 ImageData.new took Image's alias file, String |
  # Filesystem::File | Data, where it took Filesystem::FileData | String;
  # a FileData is a Data.
  def test_a_type_alias_and_a_subclass_are_seen_through
    image = recorded("image")

    assert_empty image.breaks
    assert_includes image.added, "Lota::Image.new_cube_faces"
  end

  # Inside module Lota, RBS looks for Thread::Backtrace in Lota::Thread,
  # finds none, and leaves the name as written. Naming it from the root is
  # the same type.
  def test_naming_from_the_root_a_type_that_resolved_nowhere_is_no_change
    signature = -> (type) { <<~RBS }
      module Lota
        module Thread
        end

        def self.where: (Array[#{type}]? locations) -> String
      end
    RBS

    assert_empty compare(signature.call("Thread::Backtrace::Location"), signature.call("::Thread::Backtrace::Location")).breaks
    assert_equal 1, compare(signature.call("Thread::Backtrace::Location"), signature.call("::Thread::Backtrace")).breaks.size
  end

  def test_private_methods_and_names_outside_lota_are_not_its_api
    result = compare(<<~BEFORE, <<~AFTER)
      module Lota
        private def self.helper: () -> nil
        def self.other: () -> nil
        private
        def self.hidden: () -> nil
      end
      module Fiddle
        def self.gone: () -> nil
      end
    BEFORE
      module Lota
        def self.other: () -> nil
      end
    AFTER

    assert_empty result.breaks
  end

  def test_a_renamed_positional_parameter_is_no_change
    assert_empty compare("module Lota\n  def self.f: (Integer a) -> nil\nend\n", "module Lota\n  def self.f: (Integer b) -> nil\nend\n").breaks
  end

  def test_a_narrowed_parameter_is_a_change
    result = compare("module Lota\n  def self.f: (Integer | String a) -> nil\nend\n", "module Lota\n  def self.f: (Integer a) -> nil\nend\n")

    assert_equal 1, result.breaks.size
    assert_match(/\Achanged Lota\.f: \(::Integer \| ::String a\) -> nil is no longer accepted; now \(::Integer a\) -> nil\z/, result.breaks.first.to_s)
  end

  def test_a_new_required_argument_is_a_change_and_a_new_optional_one_is_not
    before = "module Lota\n  def self.f: (Integer a) -> nil\nend\n"

    refute_empty compare(before, "module Lota\n  def self.f: (Integer a, Integer b) -> nil\nend\n").breaks
    assert_empty compare(before, "module Lota\n  def self.f: (Integer a, ?Integer b) -> nil\nend\n").breaks
  end

  def test_keywords_are_matched_by_name
    before = "module Lota\n  def self.f: (?size: Integer) -> nil\nend\n"

    refute_empty compare(before, "module Lota\n  def self.f: (?width: Integer) -> nil\nend\n").breaks
    refute_empty compare(before, "module Lota\n  def self.f: (size: Integer) -> nil\nend\n").breaks
    assert_empty compare(before, "module Lota\n  def self.f: (?size: Integer | Float, ?scale: Float) -> nil\nend\n").breaks
  end

  def test_a_narrowed_return_is_kept
    assert_empty compare("module Lota\n  def self.f: () -> Integer?\nend\n", "module Lota\n  def self.f: () -> Integer\nend\n").breaks
  end

  def test_a_block_that_becomes_required_is_a_change
    before = "module Lota\n  def self.f: () ?{ () -> void } -> nil\nend\n"

    refute_empty compare(before, "module Lota\n  def self.f: () { () -> void } -> nil\nend\n").breaks
    assert_empty compare(before, "module Lota\n  def self.f: (?Integer a) ?{ () -> void } -> nil\nend\n").breaks
  end

  def test_removed_constants_classes_and_attributes_are_breaks
    result = compare(<<~BEFORE, <<~AFTER)
      module Lota
        LIMIT: Integer
        class Thing
          attr_reader size: Integer
        end
      end
    BEFORE
      module Lota
      end
    AFTER

    assert_equal ["removed Lota::LIMIT: ::Integer", "removed Lota::Thing: class", "removed Lota::Thing#size: () -> ::Integer"],
      result.breaks.map(&:to_s)
  end

  def test_a_changed_constant_type_is_a_change
    result = compare("module Lota\n  LIMIT: Integer\nend\n", "module Lota\n  LIMIT: String\nend\n")

    assert_equal ["changed Lota::LIMIT: ::Integer is no longer accepted; now ::String"], result.breaks.map(&:to_s)
  end

  def test_initialize_is_the_signature_of_new
    before = "module Lota\n  class Thing\n    def initialize: (Integer a) -> void\n  end\nend\n"
    after = "module Lota\n  class Thing\n    def self.new: (Integer a, ?Integer b) -> Thing\n  end\nend\n"

    assert_empty compare(before, after).breaks
  end

  # Asserts that +kept+ names what a game that called Lota.f as the overload
  # +before+ loses nothing by when it becomes +after+, or that it does.
  def assert_kept(before, after, kept: true, declared: "")
    trees = [before, after].map { |overload| "module Lota\n#{declared}  def self.f: #{overload}\nend\n" }
    breaks = compare(*trees).breaks

    assert_equal kept, breaks.empty?, "#{before} became #{after}: #{breaks.join("\n")}"
  end

  def refute_kept(before, after, declared: "") = assert_kept(before, after, kept: false, declared:)

  def test_a_rest_is_kept_by_one_as_wide
    assert_kept "(*Integer) -> nil", "(*Integer | String) -> nil"
    assert_kept "(Integer, *Integer) -> nil", "(*Integer) -> nil"
    refute_kept "(*Integer) -> nil", "(*String) -> nil"
    refute_kept "(*Integer) -> nil", "(?Integer, ?Integer) -> nil"
  end

  def test_any_keyword_is_kept_by_one_as_wide
    assert_kept "(**Integer) -> nil", "(**Integer | String) -> nil"
    assert_kept "(size: Integer) -> nil", "(**Integer) -> nil"
    refute_kept "(**Integer) -> nil", "(**String) -> nil"
    refute_kept "(**Integer) -> nil", "(?size: Integer) -> nil"
  end

  # Nothing here compares an argument that follows a rest, so a method with
  # one counts as changed.
  def test_what_cannot_be_compared_is_a_change
    refute_kept "(*Integer, String) -> nil", "(*Integer | Float, String) -> nil"
    refute_kept "(?) -> nil", "(Integer) -> nil"
    refute_kept "[T] (T) -> T", "[T, U] (T) -> T"
  end

  def test_a_result_of_void_may_become_anything
    assert_kept "() -> void", "() -> Integer"
    refute_kept "() -> Integer", "() -> void"
  end

  def test_a_type_that_takes_any_value_takes_every_other
    assert_kept "(Integer) -> nil", "(untyped) -> nil"
    refute_kept "(untyped) -> nil", "(Integer) -> nil"
  end

  def test_bool_takes_true_and_false_and_no_other_literal
    assert_kept "(true | false) -> nil", "(bool) -> nil"
    refute_kept "(1) -> nil", "(bool) -> nil"
  end

  def test_a_tuple_is_kept_by_one_of_as_many_types_each_as_wide
    assert_kept "([Integer, String]) -> nil", "([Integer | Float, String]) -> nil"
    refute_kept "([Integer, String]) -> nil", "([Integer, Integer]) -> nil"
    refute_kept "([Integer, String]) -> nil", "([Integer, String, String]) -> nil"
    refute_kept "([Integer]) -> nil", "(Array[Integer]) -> nil"
  end

  def test_a_subclass_and_what_includes_a_module_are_taken_where_the_wider_type_is
    declared = <<-RBS
      module Named
      end
      class Shape
        include Named
      end
      class Circle < Shape
        include Named
      end
    RBS

    assert_kept("(Circle) -> nil", "(Shape) -> nil", declared:)
    assert_kept("(Circle) -> nil", "(Named) -> nil", declared:)
    refute_kept("(Shape) -> nil", "(Circle) -> nil", declared:)
  end

  def test_an_alias_is_what_it_stands_for_however_often_it_names_itself
    assert_kept "(Integer) -> nil", "(size) -> nil", declared: "  type size = Integer | String\n"
    assert_kept "(Integer) -> nil", "(tree) -> nil", declared: "  type tree = Integer | Array[tree] | tree\n"
    refute_kept "(Integer) -> nil", "(list[Integer]) -> nil", declared: "  type list[T] = T | Array[T]\n"
  end

  def test_a_blocks_shape_may_change_only_the_names_of_its_parameters
    block = "() { (Integer a, ?String b, *Float c, d: Integer, ?e: String, **Float f) -> nil } -> nil"

    assert_kept block, "() { (Integer g, ?String h, *Float i, d: Integer, ?e: String, **Float j) -> nil } -> nil"
    refute_kept block, block.sub("?String", "?Integer")
    refute_kept "() { (*Integer, String) -> nil } -> nil", "() { (*Integer, Float) -> nil } -> nil"
    refute_kept "() { (?) -> nil } -> nil", "() { () -> nil } -> nil"
  end

  def test_a_block_may_be_taken_where_none_was_and_never_the_reverse
    assert_kept "() -> nil", "() ?{ () -> void } -> nil"
    refute_kept "() -> nil", "() { () -> void } -> nil"
    refute_kept "() ?{ () -> void } -> nil", "() -> nil"
  end

  EVERY_KIND = <<~RBS
    module Lota
      interface _Drawn
        def draw: () -> void
      end
      type size = Integer
      module Named
      end
      class Thing
        include Named
        extend Named
        prepend Named
        attr_writer width: Integer
        attr_accessor height: Integer
        attr_reader self.count: Integer
        def grow: () -> void
        alias enlarge grow
        private attr_reader secret: Integer
        private
        attr_reader hidden: Integer
        public
        def initialize_copy: (Thing) -> void
        def self?.make: () -> void
      end
      class Other = Thing
    end
  RBS

  def test_each_kind_of_declaration_is_part_of_the_api
    names = compare("module Lota\nend\n", EVERY_KIND).added

    assert_equal [
      "Lota::Named",
      "Lota::Other",
      "Lota::Thing",
      "Lota::Thing extends Lota::Named",
      "Lota::Thing includes Lota::Named",
      "Lota::Thing prepends Lota::Named",
      "Lota::Thing#enlarge",
      "Lota::Thing#grow",
      "Lota::Thing#height",
      "Lota::Thing#height=",
      "Lota::Thing#width=",
      "Lota::Thing.count",
      "Lota::Thing.make",
      "Lota::_Drawn#draw",
      "Lota::size",
    ].sort, names
  end

  def test_an_include_a_superclass_an_alias_and_a_type_that_change_are_breaks
    changed = EVERY_KIND.sub("    include Named\n", "").sub("class Thing", "class Thing < String")
      .sub("alias enlarge grow", "alias enlarge make").sub("size = Integer", "size = String").sub("Other = Thing", "Other = Named")
    changed = changed.sub("class Other", "module Other")

    assert_equal [
      "removed Lota::Thing includes Lota::Named",
      "changed Lota::Other",
      "changed Lota::Thing",
      "changed Lota::Thing#enlarge",
      "changed Lota::size",
    ], compare(EVERY_KIND, changed).breaks.map { |found| "#{found.how} #{found.name}" }
  end
end
