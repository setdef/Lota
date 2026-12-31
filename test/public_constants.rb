# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# What Ruby lets a game reach of Lota by name: each constant that Lota's own
# files define in a public module or class, however deep, by its full name.
module PublicConstants
  LIB = File.expand_path("../lib", __dir__)

  # The names in +namespace+, sorted.
  def self.names(namespace = Lota)
    within(namespace, "Lota").sort
  end

  # The names in +mod+, which a game reaches by +path+. A constant that a
  # test or a game defines in Lota is its own.
  private_class_method def self.within(mod, path)
    own = mod.constants(false).select { |name| mod.const_source_location(name, false).first&.start_with?(LIB) }
    own.flat_map do |name|
      full_name = "#{path}::#{name}"
      value = mod.const_get(name, false)
      # Another name for a class, such as Lota::Physics::Fixture, has what the class has.
      (value.is_a?(Module) && value.name == full_name) ? [full_name, *within(value, full_name)] : [full_name]
    end
  end
end
