# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class TextureTypes < ::Data.define(:"2d", :volume, :array, :cube)
      include Lota::Record
    end
  end
end
