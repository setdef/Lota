# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "test_helper"

# The constants inside a module that a game uses, but that only Lota's own
# code reads.
class PrivateConstantsTest < Minitest::Test
  INTERNAL = {
    Lota::Audio => %i[EFFECT_SETTINGS],
    Lota::Boot => %i[MODULES],
    Lota::Data => %i[Packing],
    Lota::Filesystem => %i[BINARY_MAGIC WRONG_MODE],
    Lota::Graphics => %i[RenderTargets SCREENSHOT_TARGETS TextureSettings],
    Lota::Settings => %i[UnknownSettings],
    Lota::Thread => %i[Body Message],
  }.freeze

  def test_a_game_cannot_reach_them
    INTERNAL.each { |namespace, names| assert_empty namespace.constants & names, namespace.name }
  end
end
