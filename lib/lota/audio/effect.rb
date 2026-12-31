# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Audio
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib
    #
    # The name of every setting of every type of effect LÖVE has
    # (src/modules/audio/Effect.cpp:179-292), each once, which are the
    # fields of an Effect.
    EFFECT_SETTINGS = %i[
      type
      volume
      gain
      highgain
      density
      diffusion
      decaytime
      decayhighratio
      earlygain
      earlydelay
      lategain
      latedelay
      roomrolloff
      airabsorption
      highlimit
      waveform
      phase
      rate
      depth
      feedback
      delay
      edge
      lowcut
      center
      bandwidth
      tapdelay
      damping
      spread
      frequency
      highcut
      enable
      lowgain
      lowmidgain
      lowmidfrequency
      lowmidbandwidth
      highmidgain
      highmidfrequency
      highmidbandwidth
].freeze
    private_constant :EFFECT_SETTINGS

    class Effect < ::Data.define(*EFFECT_SETTINGS)
      include Lota::Record

      # The Effect of +pairs+, the names and values the engine gives, with
      # every other field +nil+.
      private_class_method def self.of(pairs)
        given = pairs.to_h { |name, value| [name.to_sym, value.is_a?(String) ? value.to_sym : value] }
        new(*EFFECT_SETTINGS.map { |member| given[member] })
      end
    end
    # SPDX-SnippetEnd
  end
end
