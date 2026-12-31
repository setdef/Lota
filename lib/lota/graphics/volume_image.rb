# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module VolumeImage
      def self.new(*, **settings)
        VolumeTexture.new(*, **settings)
      end

      def self.===(object)
        VolumeTexture === object
      end
    end
  end
end
