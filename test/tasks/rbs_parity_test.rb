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
    %i[RbsParityModuleWithNew RbsParityModuleWithoutNew RbsParityClassWithInitialize RbsParityWrapped RbsParityInherited RbsParityModuleWithName RbsParityShape RbsParityCircle RbsParityGame].each do |name|
      Object.__send__(:remove_const, name) if Object.const_defined?(name, false)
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
end
