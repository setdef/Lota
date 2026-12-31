# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

# Loaded with ruby -r into the lota program by
# test/native/bench_game_test.rb, ahead of rake bench's game: counts each
# call that a scenario of the game makes, with its arguments, and writes the
# counts to LOTA_BENCH_CALLS_LOG as the program ends.
#
# BENCH_TEST_JIT names a JIT for RubyVM to say it runs, whichever this Ruby
# has, so that the game's report is checked under each on every system.
require "json"
require "lota"
require "lota_native_test"

# The counts, by the call as it would be written.
module BenchCalls
  COUNTS = Hash.new(0)

  # Counts the calls of +methods+ on +owner+, which +label+ names.
  def self.watch(owner, label, methods)
    owner.singleton_class.prepend(Module.new do
      methods.each do |name|
        define_method(name) do |*arguments, &block|
          BenchCalls::COUNTS["#{label}.#{name}(#{arguments.join(', ')})"] += 1
          super(*arguments, &block)
        end
      end
    end)
  end
end

BenchCalls.watch(Lota::Graphics, "Graphics",
  %i[push translate color= color rectangle print pop width dimensions])
# Lota::Native is private, and a bare name inside the module finds it.
module Lota
  BenchCalls.watch(Native::Graphics, "Native", %i[set_color rectangle])
end
BenchCalls.watch(LotaNativeTest, "Test", %i[noop_rectangle])

# The method of the game's own that the scenario ruby_noop calls.
TracePoint.new(:call) do |point|
  BenchCalls::COUNTS["nothing"] += 1 if point.method_id == :nothing && point.self.to_s == "BenchScenarios"
end.enable

if (jit = ENV.fetch("BENCH_TEST_JIT", nil))
  name = (jit == "zjit") ? :ZJIT : :YJIT
  RubyVM.const_set(name, Module.new) unless RubyVM.const_defined?(name)
  RubyVM.const_get(name).singleton_class.prepend(Module.new { define_method(:enabled?) { true } })
end

at_exit { File.write(ENV.fetch("LOTA_BENCH_CALLS_LOG"), JSON.generate(BenchCalls::COUNTS)) }
