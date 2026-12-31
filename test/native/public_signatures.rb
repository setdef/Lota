# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbs"
require "rbs/test"

# The signatures that a game's developer gets, read by RBS, for tests that
# compare them with what the engine returns.
class PublicSignatures
  SIG = File.expand_path("../../sig", __dir__)

  # Every element of an Array is checked, however long it is.
  EVERY = nil

  def initialize
    loader = RBS::EnvironmentLoader.new
    %w[lota.rbs lota fiddle.rbs].each { |path| loader.add(path: Pathname(File.join(SIG, path))) }
    @builder = RBS::DefinitionBuilder.new(env: RBS::Environment.from_loader(loader).resolve_type_names)
  end

  # Each field of +record+ that has a value its signature doesn't say, with
  # the value and the type.
  def wrong_fields(record)
    methods = instance(record.class).methods
    record.to_h.filter_map do |field, value|
      type = methods.fetch(field).method_types.first.type.return_type
      "#{record.class}##{field} is #{value.inspect}, and its signature says #{type}" unless value?(record, value, type)
    end
  end

  # Each getter of +receiver+, a module or an object of Lota's, that returned
  # what its signature doesn't say, with the value and the types.
  def wrong_getters(receiver)
    getters(definition(receiver)).filter_map do |name, method|
      value = receiver.public_send(name)
      types = method.method_types.map { |type| type.type.return_type }
      next if types.any? { |type| value?(receiver, value, type) }

      "#{receiver.is_a?(Module) ? receiver : receiver.class} #{name} returned #{value.inspect}, and its signature says #{types.join(' | ')}"
    end
  end

  # Each public method of Lota's that a game gives an argument or a block, and
  # whose signature promises what it returns, as "Lota::Audio.play" or
  # "Lota::Data#float". Writers return what they are given, and the
  # constructors of records are Ruby's.
  def with_arguments
    @builder.env.class_decls.each_key.flat_map do |type_name|
      mod = type_name.to_s.delete_prefix("::")
      next [] unless mod.start_with?("Lota")

      names_of(@builder.build_singleton(type_name), type_name).map { |name| "#{mod}.#{name}" }
        .reject { |name| name.end_with?(".new") && record?(mod) } +
        names_of(@builder.build_instance(type_name), type_name).map { |name| "#{mod}##{name}" }
    end
  end

  # What the signature of +name+, one of with_arguments, says that a call of it
  # on +receiver+ doesn't keep, with the arguments and the value it returned,
  # or nil. Some overload has to take the arguments and promise the value.
  def wrong_call(name, receiver, arguments, value, block)
    mod, kind, method_name = name.partition(/[.#]/)
    # The type's name comes from +name+, not from Module#name, which
    # Lota::Sensor.name shadows.
    type_name = RBS::TypeName.parse("::#{mod}")
    definition = (kind == ".") ? @builder.build_singleton(type_name) : @builder.build_instance(type_name)
    method = definition.methods.fetch(method_name.to_sym)
    trace = RBS::Test::CallTrace.new(method_name: method_name.to_sym, block_calls: [], block_given: !block.nil?,
      method_call: RBS::Test::ArgumentsReturn.return(arguments:, value:))
    return if method.method_types.any? do |type|
      checker(receiver).method_call(method_name.to_sym, type, trace, errors: []).empty?
    end

    "#{name} given #{arguments.inspect} returned #{value.inspect}, and its signature says #{method.method_types.join(' | ')}"
  end

  # The full name of each public class and module of Lota's that has getters of
  # its own.
  def with_getters
    @builder.env.class_decls.each_key.filter_map do |type_name|
      own = [@builder.build_instance(type_name), @builder.build_singleton(type_name)].any? do |definition|
        getters(definition).any? { |_name, method| method.defined_in == type_name }
      end
      type_name.to_s.delete_prefix("::") if own
    end
  end

  # The methods of +definition+ that a game calls with no argument for a number
  # of results that the signature gives, as a tuple, by name.
  private def getters(definition)
    definition.methods.select do |name, method|
      method.public? && method.defined_in.to_s.start_with?("::Lota") && !name.start_with?("set_") &&
        method.method_types.all? { |type| getter?(type) }
    end
  end

  private def names_of(definition, type_name)
    definition.methods.filter_map do |name, method|
      next unless method.public? && method.defined_in == type_name && !name.end_with?("=") && !name.end_with?("!")

      name if method.method_types.any? { |type| promises?(type) }
    end
  end

  # Whether +method_type+ takes an argument or a block and says what comes
  # back.
  private def promises?(method_type)
    function = method_type.type
    takes = method_type.block || (function.is_a?(RBS::Types::Function) && !function.param_to_s.empty?)
    takes && !%w[void nil self].include?(function.return_type.to_s)
  end

  private def record?(mod) = !!(Object.const_get(mod) < Lota::Record)

  private def definition(receiver)
    receiver.is_a?(Module) ? @builder.build_singleton(type_name(receiver)) : instance(receiver.class)
  end

  private def instance(mod) = @builder.build_instance(type_name(mod))

  private def type_name(mod) = RBS::TypeName.parse("::#{mod.name}")

  private def getter?(method_type)
    function = method_type.type
    function.is_a?(RBS::Types::Function) && method_type.block.nil? && function.required_positionals.empty? && tuple?(function.return_type)
  end

  private def tuple?(type)
    type.is_a?(RBS::Types::Tuple) || (type.is_a?(RBS::Types::Union) && type.types.all? { |member| tuple?(member) })
  end

  private def value?(receiver, value, type) = checker(receiver).value(value, type)

  private def checker(receiver)
    check = RBS::Test::TypeCheck
    context = receiver.is_a?(Module) ? check::SingletonContext.of(receiver) : check::InstanceContext.of(receiver)
    check.new(context:, builder: @builder, sample_size: EVERY, unchecked_classes: [])
  end
end
