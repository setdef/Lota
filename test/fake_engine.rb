# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "replaced_method"

module Lota
  # Stands in for the engine while a test starts or runs a game, so that it
  # opens no module and no window, and records what the engine was asked for,
  # in order.
  module ::FakeEngine
    include ReplacedMethod

    # The engine's modules that a game's settings can turn off.
    MODULES = %i[Data Thread Timer Event Keyboard Joystick Mouse Touch Sound System Sensor Audio Image Video Font Window Graphics Math Physics].freeze

    # What the engine answers, by the name a call is recorded under.
    ANSWERS = {
      "Filesystem.open?" => false,
      "Filesystem.fused?" => false,
      "Filesystem.source" => "the game",
      "Filesystem.identity" => "saved",
      "Filesystem.executable_path" => "/opt/lota",
      "Filesystem.user_directory" => "/home/player",
      "System.os" => "Linux",
      "Audio.open" => [],
      "Audio.apply_bundle_category" => false,
      "Window.open?" => true,
      "Event.open?" => true,
      "Timer.open?" => true,
      "set_mode" => true,
    }.freeze

    # Runs the block while the engine answers from ANSWERS, or from
    # +answers+, and returns the calls it recorded, each a name and then the
    # arguments.
    def with_engine(answers = {}, &) = with_fakes(engine_calls, ANSWERS.merge(answers), &)

    # Runs the block while each owner, method, and name of +fakes+ records a
    # call and answers what +answers+ has for the name, or what a Proc there
    # returns for the call's arguments.
    def with_fakes(fakes, answers, &)
      calls = []
      replacing_all(fakes.map { |owner, method, name| [owner, method, recording(calls, name, answers[name])] }, &)
      calls
    end

    private def recording(calls, name, answer)
      -> (*arguments, **options) do
        calls << [name, *arguments, *(options unless options.empty?)]
        answer.is_a?(Proc) ? answer.call(*arguments) : answer
      end
    end

    private def replacing_all(fakes, &block)
      (owner, method, answer), *rest = fakes
      return block.call unless owner

      replacing(owner, method, answer) { replacing_all(rest, &block) }
    end

    private def engine_calls
      native = Native
      opens = MODULES.map { |name| [native.const_get(name), :open, "#{name}.open"] }
      opens + named(native::Filesystem, "Filesystem", :open?, :open, :init, :set_source, :executable_path, :set_android_save_external) +
        named(Filesystem, "Filesystem", :fused=, :fused?, :identity=, :identity, :source, :user_directory) +
        named(native::System, "System", :os) + named(native::Graphics, "Graphics", :set_gamma_correct, :set_low_power_preferred, :set_renderers) +
        named(native::Window, "Window", :set_high_dpi_allowed, :open?, :show_message_box) + named(native::Touch, "Touch", :set_trackpad_touch) +
        named(native::Audio, "Audio", :apply_bundle_category, :set_mix_with_system, :set_request_recording_permission) +
        named(native::Event, "Event", :open?) + named(native::Timer, "Timer", :open?) + lotas_calls
    end

    # The calls that Lota makes of its own modules, which make calls of the
    # engine's that a test has no window for.
    private def lotas_calls
      [[Event, :pump, "pump"], [Timer, :step, "step"], [Window, :set_icon, "set_icon"], [Window, :title=, "title="], [Window, :set_mode, "set_mode"]]
    end

    private def named(owner, label, *methods) = methods.map { |method| [owner, method, label ? "#{label}.#{method}" : method.to_s] }
  end
end
