# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Record
    def [](name)
      return nil unless name.is_a?(String) || name.is_a?(Symbol)

      field = name.to_sym
      members.include?(field) ? public_send(field) : nil
    end
  end
end
