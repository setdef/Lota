# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# The names a check allows, each with its reason, as rbs_exceptions.rb
# lists those of rake rbs:parity.
class Lint
  def self.load(path) = new(path)

  def initialize(path)
    instance_eval(File.read(path))
  end

  # Allows +name+ under the check named +lint+.
  def allow(name, lint:, reason:)
    named(lint) << name
  end

  # The names allowed under the check named +lint+.
  def keys(lint:)
    named(lint).dup
  end

  private def named(lint)
    (@named ||= Hash.new { |hash, key| hash[key] = [] })[lint]
  end
end
