# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module Text
      def self.new(font, text = nil)
        Deprecation.mark("Lota::Graphics::Text.new", :function, :renamed, "Lota::Graphics::TextBatch.new",
          where: Deprecation.where(caller_locations(1, 1)))
        TextBatch.new(font, text)
      end

      def self.===(object)
        object.is_a?(TextBatch)
      end
    end
  end
end
