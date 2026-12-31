# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Window
    class FullscreenMode < ::Data.define(:width, :height, :refreshrate)
      include Lota::Record
    end
  end
end
