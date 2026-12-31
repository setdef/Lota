# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Audio
    #--
    # SPDX-SnippetBegin
    # SPDX-SnippetCopyrightText: 2006-2026 LOVE Development Team
    # SPDX-License-Identifier: Zlib
    class Filter < ::Data.define(:type, :volume, :lowgain, :highgain)
      include Lota::Record

      # The Filter of +pairs+, the names and values the engine gives, with
      # every other field +nil+.
      private_class_method def self.of(pairs)
        given = pairs.to_h { |name, value| [name.to_sym, value.is_a?(String) ? value.to_sym : value] }
        new(*%i[type volume lowgain highgain].map { |member| given[member] })
      end
    end
    # SPDX-SnippetEnd
  end
end
