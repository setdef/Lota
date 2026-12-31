# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module ArrayImage
      def self.new(*, **settings)
        ArrayTexture.new(*, **settings)
      end

      def self.===(object)
        ArrayTexture === object
      end
    end
  end
end
