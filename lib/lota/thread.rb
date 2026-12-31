# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "thread/message"
require_relative "thread/body"
require_relative "thread/channel"
require_relative "thread/thread"

module Lota
  module Thread
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib

    #--
    def self.channel(name)
      Channel.__send__(:from_native, Native::Thread.channel(name))
    end

    # SPDX-SnippetEnd
  end
end
