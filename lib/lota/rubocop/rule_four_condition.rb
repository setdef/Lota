# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module RuboCop
  module Cop
    module Lota
      class RuleFourCondition < Base
        MSG = "%<call>s returns an Array, which is always true; test its first result."
        LOOPS = %i[while until while_post until_post].freeze
        ACCESSORS = RULE_FOUR_METHODS.keys.to_h do |scope|
          [scope.delete_prefix("Lota::").gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase, scope]
        end.freeze

        def on_send(node)
          # @type var node: RuboCop::AST::Node
          name = node.children[1].to_s
          scope = scope_of(node.receiver)
          return unless scope && RULE_FOUR_METHODS.fetch(scope, []).include?(name)
          return unless condition?(node)

          add_offense(node, message: format(MSG, call: "#{scope}.#{name}"))
        end

        # The Lota module a receiver names, or nil.
        private def scope_of(receiver)
          return unless receiver

          if receiver.const_type?
            name = receiver.const_name.delete_prefix("::")
            name if RULE_FOUR_METHODS.key?(name)
          elsif receiver.send_type? && lota?(receiver.receiver)
            ACCESSORS[receiver.children[1].to_s]
          end
        end

        private def lota?(node)
          return false unless node

          if node.const_type?
            node.const_name.delete_prefix("::") == "Lota"
          else
            node.send_type? && node.receiver.nil? && node.children[1] == :lota
          end
        end

        private def condition?(node)
          outermost = node
          while (outer = outermost.parent) && outer.begin_type? && outer.children.one?
            outermost = outer
          end
          parent = outermost.parent
          return false unless parent

          case parent.type
          when :if, *LOOPS then parent.children.first.equal?(outermost)
          when :and, :or then parent.children.first.equal?(outermost) || condition?(parent)
          when :send then parent.children[1] == :! && parent.children.first.equal?(outermost)
          else false
          end
        end
      end
    end
  end
end
