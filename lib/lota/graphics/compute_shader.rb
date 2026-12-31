# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    module ComputeShader
      def self.new(source, second = nil, defines: nil, debugname: nil, write: nil)
        ArgumentCount.none_after(1, source.nil? || second.nil?)
        Shader.__send__(:compute, source, second, Deprecation.where(caller_locations(1, 1)), defines:, debugname:, write:)
      end

      def self.===(object)
        case object
        when Shader then object.stage?(:compute)
        else false
        end
      end
    end
  end
end
