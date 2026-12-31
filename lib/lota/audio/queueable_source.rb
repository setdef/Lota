# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Audio
    module QueueableSource
      def self.new(samplerate, bitdepth, channels, buffers = 0)
        Source.__send__(:from_native, Native::Audio.new_queueable_source(samplerate, bitdepth, channels, buffers))
      end

      def self.===(object)
        object.is_a?(Source) && object.get_type == :queue
      end
    end
  end
end
