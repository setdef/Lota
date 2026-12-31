# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Stats < ::Data.define(:drawcalls, :drawcallsbatched, :canvasswitches, :shaderswitches, :textures, :fonts,
      :buffers, :texturememory, :buffermemory)
      include Lota::Record
    end
  end
end
