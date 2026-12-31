# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class SystemLimits < ::Data.define(:pointsize, :texturesize, :volumetexturesize, :cubetexturesize, :texturelayers,
      :texelbuffersize, :shaderstoragebuffersize, :threadgroupsx,
      :threadgroupsy, :threadgroupsz, :multicanvas, :texturemsaa, :anisotropy)
      include Lota::Record
    end
  end
end
