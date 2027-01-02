# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "../test_helper"
require_relative "../../tasks/rbs_parity"
require "fileutils"
require "tmpdir"

# RbsParity reads a method called new on a class as its constructor, which
# initialize implements, and on a module as an ordinary module method.
class RbsParityTest < Minitest::Test
  def setup
    @root = Dir.mktmpdir
    @lib = File.join(@root, "lib")
    @sig = File.join(@root, "sig")
    Dir.mkdir(@lib)
    Dir.mkdir(@sig)
  end

  def teardown
    Object.constants.grep(/\ARbsParity[A-Z]/).each do |name|
      Object.__send__(:remove_const, name) unless name == :RbsParityTest
    end
    FileUtils.rm_rf(@root)
  end

  # Writes +ruby+ into lib and +rbs+ into sig, loads the Ruby, and returns
  # what RbsParity finds, given +options+.
  def violations(ruby, rbs, **)
    file = File.join(@lib, "example.rb")
    File.write(file, ruby)
    File.write(File.join(@sig, "example.rbs"), rbs)
    load file
    RbsParity.new(sig_dirs: [@sig], lib_dirs: [@lib], **).violations
  end

  # Lota::Native prepends to each bound class an anonymous module whose
  # methods call super (ext/lota/native/binding.hpp, install_engine_calls),
  # so the method the class defines still implements its signature, and a
  # method only an ancestor defines still does not.
  def test_a_method_a_prepended_wrapper_calls_is_the_classs_own
    found = violations(<<~RUBY, <<~RBS)
      class RbsParityInherited
        def inherited = 1
      end

      class RbsParityWrapped < RbsParityInherited
        def own = 1
        prepend(Module.new do
          def own = super
          def inherited = super
        end)
      end
    RUBY
      class RbsParityInherited
        def inherited: () -> Integer
      end

      class RbsParityWrapped < RbsParityInherited
        def own: () -> Integer

        def inherited: () -> Integer
      end
    RBS

    expected = "RbsParityWrapped#inherited: declared in sig/ but only inherited from RbsParityInherited; " \
      "define it here or drop the declaration"

    assert_equal [expected], found
  end

  # Lota::Object defines the reader of the engine object that each of its
  # subclasses wraps, and each subclass's signature gives the object's class.
  def test_a_subclass_may_narrow_the_type_of_an_inherited_reader_but_of_no_other_method
    found = violations(<<~RUBY, <<~RBS)
      class RbsParityShape
        attr_reader :native
        def area = 1
      end

      class RbsParityCircle < RbsParityShape
      end
    RUBY
      class RbsParityShape
        attr_reader native: Numeric

        def area: () -> Numeric
      end

      class RbsParityCircle < RbsParityShape
        attr_reader native: Integer

        def area: () -> Integer
      end
    RBS

    assert_equal [
"RbsParityCircle#area: declared in sig/ but only inherited from RbsParityShape; " \
  "define it here or drop the declaration",
], found
  end

  # A game defines its callbacks, so lib/ has none of those that Lota's
  # signatures declare for it.
  def test_an_interfaces_methods_are_missing_unless_the_librarys_caller_supplies_them
    ruby = "module RbsParityGame\nend\n"
    rbs = <<~RBS
      interface _RbsParityCallbacks
        def update: (?) -> void
      end

      module RbsParityGame
        include _RbsParityCallbacks
      end
    RBS

    assert_equal ["RbsParityGame#update: declared in sig/ but not defined in lib/"], violations(ruby, rbs)
    assert_empty violations(ruby, rbs, supplied: ["_RbsParityCallbacks"])
  end

  def test_a_module_that_defines_new_matches_its_signature
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityModuleWithNew
        def self.new = 1
      end
    RUBY
      module RbsParityModuleWithNew
        def self.new: () -> Integer
      end
    RBS

    assert_empty found
  end

  def test_a_module_that_declares_new_without_defining_it_is_reported
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityModuleWithoutNew
        def self.other = 1
      end
    RUBY
      module RbsParityModuleWithoutNew
        def self.new: () -> Integer

        def self.other: () -> Integer
      end
    RBS

    assert_equal ["RbsParityModuleWithoutNew.new: declared in sig/ but not defined in lib/"], found
  end

  # Lota::Native::Sensor.name takes the sensor type to name, as LÖVE's
  # sensor:getName does.
  def test_a_module_whose_own_name_takes_an_argument_is_compared_by_its_constant
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityModuleWithName
        def self.name(sensor) = sensor
      end
    RUBY
      module RbsParityModuleWithName
        def self.name: (String sensor) -> String

        def self.missing: () -> Integer
      end
    RBS

    assert_equal ["RbsParityModuleWithName.missing: declared in sig/ but not defined in lib/"], found
  end

  def test_a_class_whose_initialize_implements_new_matches_its_signature
    found = violations(<<~RUBY, <<~RBS)
      class RbsParityClassWithInitialize
        def initialize(value) = @value = value
      end
    RUBY
      class RbsParityClassWithInitialize
        def self.new: (Integer value) -> RbsParityClassWithInitialize
      end
    RBS

    assert_empty found
  end

  def test_a_public_method_with_no_signature_is_reported_and_a_private_one_is_not
    found = violations(<<~RUBY, "module RbsParityUnsigned\nend\n")
      module RbsParityUnsigned
        def self.singleton = 1
        def instance = 1

        private def hidden = 1
        protected def guarded = 1
      end
    RUBY

    assert_equal [
      "RbsParityUnsigned#instance: public in lib/ but has no signature",
      "RbsParityUnsigned.singleton: public in lib/ but has no signature",
], found
  end

  def test_a_declaration_that_is_no_module_in_lib_is_reported
    found = violations("RbsParityNumber = 1\n", <<~RBS)
      class RbsParityNumber
      end

      class RbsParityAbsent
      end
    RBS

    assert_equal [
      "RbsParityAbsent: declared in sig/ but not defined in lib/",
      "RbsParityNumber: declared in sig/ but not defined in lib/",
], found
  end

  def test_a_reader_that_data_generates_needs_a_signature
    found = violations(<<~RUBY, <<~RBS)
      class RbsParityGenerated < Data.define(:x)
      end
    RUBY
      class RbsParityGenerated
        def self.new: (x: Integer) -> RbsParityGenerated
      end
    RBS

    assert_equal ["RbsParityGenerated#x: public in lib/ but has no signature"], found
  end

  # Data.define and Struct.new put what they generate on the class itself
  # or a superclass with no name, and give it class methods of its own that
  # RBS's signatures of Data and Struct describe.
  def test_what_data_and_struct_generate_is_the_classs_own
    found = violations(<<~RUBY, <<~RBS)
      class RbsParityPoint < Data.define(:x)
      end

      RbsParityPair = Struct.new(:left)
    RUBY
      class RbsParityPoint
        attr_reader x: Integer

        def self.new: (x: Integer) -> RbsParityPoint
      end

      class RbsParityPair
        attr_accessor left: Integer

        def self.new: (?Integer left) -> RbsParityPair
      end
    RBS

    assert_empty found
  end

  def test_initialize_is_no_signature_of_what_data_implements
    found = violations(<<~RUBY, <<~RBS)
      RbsParityValue = Data.define(:x)
    RUBY
      class RbsParityValue
        attr_reader x: Integer

        def initialize: (x: Integer) -> void
      end
    RBS

    assert_equal [
      "RbsParityValue#initialize: declared in sig/ but Data#initialize implements it; declare self.new instead",
      "RbsParityValue.new: public in lib/ but has no signature",
], found
  end

  def test_a_class_with_neither_new_nor_initialize_is_reported
    found = violations("class RbsParityBare\nend\n", <<~RBS)
      class RbsParityBare
        def self.new: () -> RbsParityBare
      end
    RBS

    assert_equal ["RbsParityBare.new: declared in sig/ but neither new nor initialize is defined in lib/"], found
  end

  # RBS has no protected, so a protected method is declared public.
  def test_visibility_is_compared_with_protected_declared_public
    found = violations(<<~RUBY, <<~RBS)
      class RbsParitySeen
        def shown = 1
        def secret = 1
        protected def guarded = 1
        private def open = 1
        private def hidden = 1
      end
    RUBY
      class RbsParitySeen
        def guarded: () -> Integer

        def open: () -> Integer

        private

        def secret: () -> Integer

        def hidden: () -> Integer

        public

        def shown: () -> Integer
      end
    RBS

    assert_equal [
      "RbsParitySeen#open: public in sig/ but private in lib/",
      "RbsParitySeen#secret: private in sig/ but public in lib/",
], found
  end

  def test_each_attribute_declares_the_methods_it_stands_for
    found = violations(<<~RUBY, <<~RBS)
      class RbsParityAttributes
        class << self
          attr_reader :shared
        end

        attr_reader :read
        attr_writer :written
      end
    RUBY
      class RbsParityAttributes
        attr_reader self.shared: Integer

        attr_reader read: Integer

        attr_writer written: Integer

        attr_accessor both: Integer
      end
    RBS

    assert_equal [
      "RbsParityAttributes#both: declared in sig/ but not defined in lib/",
      "RbsParityAttributes#both=: declared in sig/ but not defined in lib/",
], found
  end

  def test_an_alias_declares_a_method_of_the_instance_or_the_module
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityAliases
        def self.one = 1
        def one = 1
      end
    RUBY
      module RbsParityAliases
        def self.one: () -> Integer

        def one: () -> Integer

        alias self.uno self.one

        alias un one
      end
    RBS

    assert_equal [
      "RbsParityAliases#un: declared in sig/ but not defined in lib/",
      "RbsParityAliases.uno: declared in sig/ but not defined in lib/",
], found
  end

  # A self? method is module_function's: public on the module, private on
  # what includes it.
  def test_a_module_function_is_a_public_singleton_and_a_private_instance_method
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityFunctions
        module_function

        def add = 1
      end

      module RbsParityNotFunctions
        def self.add = 1
        def add = 1
      end
    RUBY
      module RbsParityFunctions
        def self?.add: () -> Integer
      end

      module RbsParityNotFunctions
        def self?.add: () -> Integer
      end
    RBS

    assert_equal ["RbsParityNotFunctions#add: private in sig/ but public in lib/"], found
  end

  def test_an_interface_declares_its_methods_its_aliases_and_those_of_the_interfaces_it_includes
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityIncluding
        def own = 1
      end
    RUBY
      interface _RbsParityOther
        def other: () -> Integer
      end

      interface _RbsParityOwn
        include _RbsParityOther

        def own: () -> Integer

        alias mine own
      end

      module RbsParityIncluding
        include _RbsParityOwn
        include _RbsParityUndeclared
        include Comparable
      end
    RBS

    assert_equal [
      "RbsParityIncluding#mine: declared in sig/ but not defined in lib/",
      "RbsParityIncluding#other: declared in sig/ but not defined in lib/",
], found
  end

  def test_an_interface_that_a_module_extends_itself_with_declares_methods_of_the_module
    found = violations(<<~RUBY, <<~RBS)
      module RbsParityExtending
        def self.own = 1
      end
    RUBY
      interface _RbsParityExtension
        def own: () -> Integer

        def other: () -> Integer
      end

      module RbsParityExtending
        extend _RbsParityExtension
      end
    RBS

    assert_equal ["RbsParityExtending.other: declared in sig/ but not defined in lib/"], found
  end

  def test_what_the_librarys_caller_supplies_is_not_missing_from_an_interface_that_includes_it
    found = violations("module RbsParityHost\nend\n", <<~RBS, supplied: ["_RbsParityHooks"])
      interface _RbsParityHooks
        def update: (?) -> void
      end

      interface _RbsParityDrawn
        def draw: () -> void
      end

      interface _RbsParityHosted
        include _RbsParityHooks
        include _RbsParityDrawn
      end

      module RbsParityHost
        include _RbsParityHosted
      end
    RBS

    assert_equal ["RbsParityHost#draw: declared in sig/ but not defined in lib/"], found
  end

  # What rake rbs:parity runs: the lib dirs are put on the load path, and
  # every file in them is loaded.
  def test_the_command_loads_the_libraries_and_says_that_the_two_agree
    File.write(File.join(@lib, "command.rb"), "module RbsParityCommand\n  def self.run = 1\nend\n")
    File.write(File.join(@sig, "command.rbs"), "module RbsParityCommand\n  def self.run: () -> Integer\nend\n")
    load_path = []
    out = StringIO.new

    status = RbsParity.main(["--sig", @sig, "--lib", @lib], load_path:, out:, err: StringIO.new)

    assert_equal [0, [@lib]], [status, load_path]
    assert_equal "✅ Every signature has an implementation, every public method a signature, and sig/_internal/ " \
      "what no game can reach\n", out.string
  end

  def test_the_command_lists_what_disagrees_and_fails
    File.write(File.join(@lib, "loose.rb"), "module RbsParityLoose\n  Kept = 1\n  private_constant :Kept\n  def self.run = 1\nend\n")
    File.write(File.join(@sig, "loose.rbs"), "module RbsParityLoose\n  Kept: Integer\nend\n")
    out = StringIO.new
    err = StringIO.new

    status = RbsParity.main(["--sig", @sig, "--lib", @lib, "--sides", "RbsParityLoose"], load_path: [], out:, err:)

    assert_equal [1, ""], [status, out.string]
    assert_equal <<~ERROR, err.string
      ❌ Signatures and implementations disagree:
        RbsParityLoose.run: public in lib/ but has no signature
        RbsParityLoose::Kept: not public in lib/, so its signature belongs in sig/_internal/

      Fix the signature or the implementation.
    ERROR
  end
end
