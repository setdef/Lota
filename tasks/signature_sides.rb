# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "rbs"

# Checks that each signature of a namespace is on the side of
# sig/_internal/ that Ruby's visibility gives it
# (doc/contributors/design/public-surface.md).
#
# RBS has no visibility for a constant, and leaves out the folders of a
# gem's signatures whose names start with _. So the folder alone says what a
# game's developer gets, and only the loaded code says what Ruby lets a game
# reach. One class can have a signature on both sides: outside, what a game
# can call, and inside, its private and protected methods and its instance
# variables.
class SignatureSides
  INTERNAL = "/_internal/"

  # A constant, a method, or an instance variable that a signature declares,
  # by the +label+ that a reader finds it by, and whether Ruby lets a game
  # +reach+ it.
  class Declared < Data.define(:label, :reach)
    # What is wrong with a signature of it inside sig/_internal/ or, unless
    # +internal+, outside, or nil.
    def violation(internal:)
      return if reach != internal
      return "#{label}: public in lib/, so its signature belongs outside sig/_internal/" if internal

      "#{label}: not public in lib/, so its signature belongs in sig/_internal/"
    end
  end

  # A module or class that a game can reach, whose members' visibility Ruby
  # knows.
  class Reached
    VARIABLES = [RBS::AST::Members::InstanceVariable, RBS::AST::Members::ClassInstanceVariable, RBS::AST::Members::ClassVariable].freeze

    def initialize(name)
      @name = name
      @module = Object.const_get(name)
    end

    # The Declared of +member+, or nil for one that has no side of its own:
    # an include, a type, initialize, which Ruby keeps private though its
    # signature is that of new, or initialize_copy, which Ruby keeps private
    # though a game calls it by clone and dup, and the reference documents it.
    def declared(member)
      case member
      when *VARIABLES then Declared.new(label: "#{@name}: #{member.name}", reach: false)
      when RBS::AST::Members::Alias then called(member.kind, member.new_name)
      when RBS::AST::Members::AttrWriter then called(member.kind, :"#{member.name}=")
      when RBS::AST::Members::MethodDefinition, RBS::AST::Members::Attribute then called(member.kind, member.name)
      end
    end

    private def called(kind, name)
      return if %i[initialize initialize_copy].include?(name)

      instance = kind == :instance
      owner = instance ? @module : @module.singleton_class
      Declared.new(label: "#{@name}#{instance ? '#' : '.'}#{name}", reach: owner.public_method_defined?(name))
    end
  end

  # [environment] The RBS::Environment of every signature, inside and out.
  # [namespace] The name of the module whose signatures to check. Its code
  #   is loaded.
  def initialize(environment, namespace:)
    @environment = environment
    @namespace = namespace
  end

  # Every signature on the wrong side, as <tt>"key: message"</tt> lines,
  # sorted.
  def violations
    (misplaced_constants + misplaced_members).sort
  end

  # A module that a game can reach may be declared inside too, for its
  # private methods, so what is wrong there is to have no signature outside.
  private def misplaced_constants
    constants.filter_map do |name, decls|
      constant = Declared.new(label: name, reach: reachable?(name))
      constant.violation(internal: decls.all? { |decl| internal?(decl) })
    end
  end

  private def misplaced_members
    modules.select { |name, _decls| reachable?(name) }.flat_map do |name, decls|
      reached = Reached.new(name)
      decls.flat_map do |decl|
        decl.members.filter_map { |member| reached.declared(member)&.violation(internal: internal?(decl)) }
      end
    end
  end

  # Whether Ruby lets code outside the namespace name the constant +name+.
  # Module#constants leaves out the private ones.
  private def reachable?(name)
    name.split("::").map(&:to_sym).reduce(Object) do |mod, part|
      return false unless mod.constants.include?(part)

      mod.const_get(part)
    end
    true
  end

  # Each constant of the namespace with its declarations, modules among them.
  private def constants
    values = [*@environment.constant_decls, *@environment.class_alias_decls]
    modules.merge(values.to_h { |name, entry| [own_name(name), [entry.decl]] }.select { |name, _decls| ours?(name) })
  end

  # Each module and class of the namespace with its declarations.
  private def modules
    @modules ||= @environment.class_decls.to_h { |name, entry| [own_name(name), entry.each_decl.to_a] }
      .select { |name, _decls| ours?(name) }
  end

  private def ours?(name) = name == @namespace || name.start_with?("#{@namespace}::")

  private def own_name(name) = name.to_s.delete_prefix("::")

  private def internal?(declaration) = declaration.location.buffer.name.to_s.include?(INTERNAL)
end
