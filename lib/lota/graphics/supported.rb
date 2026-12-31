# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class Supported < ::Data.define(:multicanvasformats, :clampzero, :clampone, :lighten, :fullnpot,
      :pixelshaderhighp, :shaderderivatives, :glsl3, :glsl4, :instancing,
      :texelbuffer, :copytexturetobuffer, :indirectdraw, :vertexwrite, :pixelwrite, :shaderlayer)
      include Lota::Record
    end
  end
end
