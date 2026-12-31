# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module System
    def self.clipboard_text=(text)
      Native::System.set_clipboard_text(text)
    end

    def self.os
      Native::System.os
    end

    def self.clipboard_text
      Native::System.clipboard_text
    end

    def self.processor_count
      Native::System.processor_count
    end

    def self.memory_size
      Native::System.memory_size
    end

    def self.power_info
      state, percent, seconds = Native::System.power_info
      [state.to_s.to_sym, (percent if percent.is_a?(Integer)), (seconds if seconds.is_a?(Integer))]
    end

    def self.open_url(url)
      Native::System.open_url(url)
    end

    def self.vibrate(seconds = 0.5)
      Native::System.vibrate(seconds)
    end

    def self.background_music?
      Native::System.background_music?
    end

    def self.preferred_locales
      Native::System.preferred_locales
    end
  end
end
