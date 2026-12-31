# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "native_helper"

module Lota
  # What boot sets of iOS's audio session before the audio module opens. Only
  # an iOS app has a session, so here the functions that set it are replaced
  # by ones that record their calls. The Simulator check reads the session of
  # a running app (.github/phones/ios_simulator.sh).
  class BootAudioTest < Minitest::Test
    include NativeHelper

    # Stands in front of the two functions once a test names its replacements,
    # and passes every other call on. It is prepended, since Lota::Native's
    # functions already have a module prepended to them, which a method
    # redefined on the class would not replace.
    module Replaced
      singleton_class.attr_accessor :replacements

      def apply_bundle_category(...)
        replacement = Replaced.replacements&.fetch(:apply_bundle_category)
        replacement ? replacement.call(...) : super
      end

      def set_mix_with_system(...)
        replacement = Replaced.replacements&.fetch(:set_mix_with_system)
        replacement ? replacement.call(...) : super
      end
    end
    Native::Audio.singleton_class.prepend(Replaced)

    def test_no_app_but_an_ios_one_chooses_an_audio_category
      refute Native::Audio.apply_bundle_category
    end

    def test_boot_passes_mixwithsystem_when_the_app_chooses_no_category
      assert_equal [:apply_bundle_category, [:set_mix_with_system, false]], calls_of_boot(chosen: false)
    end

    # set_mix_with_system sets playback, which would replace the app's choice.
    def test_boot_leaves_the_category_the_app_chooses
      assert_equal [:apply_bundle_category], calls_of_boot(chosen: true)
    end

    # The calls boot makes to the audio session's two setters for a game
    # whose t.audio.mixwithsystem is false, in an app that chooses a category
    # when +chosen+.
    private def calls_of_boot(chosen:)
      calls = []
      boot = BootSequence.new(__dir__)
      boot.settings.audio.mixwithsystem = false
      Replaced.replacements = {
        apply_bundle_category: -> { calls.push(:apply_bundle_category) && chosen },
        set_mix_with_system: -> (mix) { calls.push([:set_mix_with_system, mix]) },
      }
      boot.__send__(:prepare_audio)
      calls
    ensure
      Replaced.replacements = nil
    end
  end
end
