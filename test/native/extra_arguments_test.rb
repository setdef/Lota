# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"
require_relative "../engine_helper"
require_relative "extra_arguments"

# A method raises ArgumentError for more arguments than it reads, where LÖVE
# ignores them (rule 44 of doc/contributors/design/translation.md).
class ExtraArgumentsTest < Minitest::Test
  # Lota's own modules that no game calls.
  PRIVATE = /\ALota::(?:Native|Callbacks|Deprecation|Fuser?|CLI)\b/

  # Where Lota's Ruby is. Some tests are inside module Lota, to reach what
  # no game can, so a process that runs their files too has test classes
  # among Lota's constants.
  LIB = File.expand_path("../../lib", __dir__)

  def setup
    EngineHelper.open_window
    @was = EngineHelper.hide_deprecation_notices
    @identity = Lota::Filesystem.identity
  end

  def teardown
    Lota::Filesystem.identity = @identity
    EngineHelper.show_deprecation_notices(@was)
  end

  # Every call that didn't raise ArgumentError, and what came of it.
  def test_an_extra_argument_raises_argument_error
    things = ExtraArguments::Things.new
    accepted = ExtraArguments::CALLS.flat_map do |name, calls|
      calls.each.with_index(1).filter_map do |call, index|
        things.instance_exec(&call)
        "#{name}, call #{index}, took it"
      rescue ArgumentError
        nil
      rescue => e
        "#{name}, call #{index}, raised #{e.class}: #{e.message}"
      end
    end

    assert_empty accepted
  end

  def test_a_shape_that_counts_its_arguments_raises_loves_error
    things = ExtraArguments::Things.new
    ExtraArguments::LOVE_RAISES.each_value do |call|
      assert_equal "Incorrect number of parameters", assert_raises(RuntimeError) { things.instance_exec(&call) }.message
    end
  end

  # Ruby refuses an extra argument by itself but for a method with a splat.
  def test_every_method_that_takes_any_number_of_arguments_is_listed
    assert_empty splatting(Lota) - ExtraArguments.listed, "say in test/native/extra_arguments.rb what each does with an extra argument"
  end

  private def splatting(mod, seen = {})
    return [] if seen.key?(mod) || mod.name.match?(PRIVATE)

    seen[mod] = true
    inner = mod.constants(false).select { |name| lotas?(mod, name) }.map { |name| mod.const_get(name) }
      .select { |value| value.is_a?(Module) && value.name.to_s.start_with?("Lota::") }
    names = mod.singleton_methods(false).select { |name| splat?(mod.method(name)) }.map { |name| "#{mod}.#{name}" }
    names += mod.public_instance_methods(false).select { |name| splat?(mod.instance_method(name)) }.map { |name| "#{mod}##{name}" }
    names << "#{mod}.new" if mod.is_a?(Class) && mod.private_method_defined?(:initialize, false) && splat?(mod.instance_method(:initialize))
    names + inner.flat_map { |value| splatting(value, seen) }
  end

  # Whether Lota defines +mod+'s constant +name+: in its Ruby, or in its
  # extension, which leaves no file to name.
  private def lotas?(mod, name)
    file, = mod.const_source_location(name)
    file.nil? || file.start_with?("#{LIB}/")
  end

  private def splat?(method)
    method.parameters.any? { |type, _name| type == :rest }
  end
end
