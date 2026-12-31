# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Window
    class Mode < ::Data.define(:fullscreentype, :fullscreen, :vsync, :msaa, :stencil, :depth, :resizable, :minwidth,
      :minheight, :borderless, :centered, :displayindex, :usedpiscale, :refreshrate, :x, :y)
      include Lota::Record
    end
  end
end
