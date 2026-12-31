# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require "open3"
require_relative "check"

module WindowsChecks
  # The lota program of the checkout, with a player's PATH.
  module LotaProgram
    # What +commands+ answers for lota run on +game+, a folder of
    # test/games, with +arguments+ and +environment+: what it printed, and
    # how it ended.
    def self.run(game, *, commands:, environment: {})
      commands.capture2e(environment.merge("PATH" => PLAYERS_PATH), RbConfig.ruby, "-w", "-I#{File.join(ROOT, 'lib')}",
        File.join(ROOT, "exe/lota"), File.join(ROOT, "test/games", game), *)
    end
  end
end
