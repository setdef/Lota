# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Run by test/native/argument_result_types_test.rb in a Ruby of its own: makes
# every call in ResultCalls::CALLS, and fails with each result that its
# signature doesn't promise, each call that raised, and each method that no
# call reached. The calls set the window's icon, which LÖVE can't unset, and
# load gamepad mappings, which it can't unload, so the process ends after them.
require "lota"
require "lota_native_test"
require_relative "../engine_helper"
require_relative "public_signatures"
require_relative "result_calls"

# Puts back what a call may have set for those after it.
def settle
  Lota::Graphics.reset
  Lota::Event.clear
end

EngineHelper.open_window

signatures = PublicSignatures.new
required = signatures.with_arguments
reached = {}
wrong = []

# Records what each call of +name+ returns, whoever makes it.
required.each do |name|
  mod, kind, method_name = name.partition(/[.#]/)
  owner = Object.const_get(mod)
  owner = owner.singleton_class if kind == "."
  owner.prepend(Module.new do
    define_method(method_name) do |*arguments, **keywords, &block|
      value = super(*arguments, **keywords, &block)
      given = keywords.empty? ? arguments : [*arguments, keywords]
      reached[name] = true
      found = signatures.wrong_call(name, self, given, value, block)
      wrong << found if found
      value
    end
  end)
end

things = ResultCalls::Things.new
ResultCalls::CALLS.each do |call|
  things.instance_exec(&call)
rescue => e
  wrong << "#{e.backtrace.grep(/result_calls/).first}: #{e.class}: #{e.message}"
ensure
  settle
end

wrong += (required - reached.keys - ResultCalls::LEFT_OUT.keys).map { |name| "#{name} has no call" }
wrong += (ResultCalls::LEFT_OUT.keys - required).map { |name| "#{name} is left out, and no signature asks for it" }
wrong += (ResultCalls::LEFT_OUT.keys & reached.keys).map { |name| "#{name} is left out, and a call reached it" }
puts "#{reached.size} of #{required.size} methods"
abort wrong.uniq.join("\n") unless wrong.empty?
