# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "boot_sequence"

module Lota
  class Boot
    def initialize(path, arguments = [], fused: false)
      @sequence = BootSequence.new(path, arguments, fused:)
    end

    def call
      @sequence.call
    end
  end
end
