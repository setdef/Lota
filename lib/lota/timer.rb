# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Timer
    def self.step
      Native::Timer.step
    end

    def self.delta
      Native::Timer.delta
    end

    def self.sleep(seconds)
      Native::Timer.sleep(seconds)
    end

    def self.fps
      Native::Timer.fps
    end

    def self.average_delta
      Native::Timer.average_delta
    end

    def self.time
      Native::Timer.time
    end
  end
end
