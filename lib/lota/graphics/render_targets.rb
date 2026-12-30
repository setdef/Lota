# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    # What drawing goes to, as Lota::Graphics.set_canvas takes it and
    # Lota::Graphics.canvas returns it: LÖVE's table of render targets and
    # its options (w_setCanvas and w_getCanvas,
    # src/modules/graphics/wrap_Graphics.cpp). :nodoc:
    class RenderTargets
      # The options of set_canvas, by name.
      OPTIONS = %i[depthstencil depth stencil shaderlayer].freeze

      class << self
        # LÖVE's values for the targets the engine has set: none, each
        # canvas, or one table of tables, ending in its options.
        def read(native)
          tables, colors, depthstencil, shaderlayer = native
          return [] if colors.empty?
          return colors.map { |fields| Texture.__send__(:from_native, fields.first) } unless tables

          options = { depthstencil: depthstencil && target_of(depthstencil), shaderlayer: shaderlayer || nil }.compact
          table = colors.map { |fields| target_of(fields) }
          [options.empty? ? table : table + [options]]
        end

        # A target LÖVE returns in getCanvas's table, as set_canvas takes
        # one: its Texture and a Hash of its layer or face and its mipmap.
        private def target_of(fields)
          native, layer, face, mipmap = fields
          [Texture.__send__(:from_native, native), { layer:, face:, mipmap: }.compact]
        end
      end

      # [canvases] The targets, as LÖVE's arguments, or its table as one
      #   Array.
      # [options] LÖVE's options by name, nil for one that is not given. The
      #   table may end in a Hash of them too, as read returns it.
      def initialize(canvases, **options)
        table = canvases.first
        *targets, last = table if canvases.one? && table.is_a?(Array)
        options = named(last).merge(options.compact) if last.is_a?(Hash)
        @canvases = last.is_a?(Hash) ? [targets] : canvases
        @options = options.compact
      end

      # +options+, which must be OPTIONS, as keywords must be.
      private def named(options)
        unknown = options.keys - OPTIONS
        raise ArgumentError, "unknown keyword: #{unknown.first.inspect}" unless unknown.empty?

        options
      end

      # Sends drawing to the targets, or to the window when there are none.
      def set
        first = @canvases.first
        if first.nil? && (@options.empty? || !@canvases.empty?)
          ArgumentCount.none_after(1, @canvases.all?(&:nil?) && @options.empty?)
          return Native::Graphics.reset_canvas
        end
        return set_with_options(ListArgument.values(@canvases)) if first.is_a?(Array)
        return set_with_options(@canvases) unless @options.empty?

        Native::Graphics.set_canvas(@canvases.map { |target| native(target) })
      end

      # LÖVE's table form: 2D textures, or targets that each have a table
      # of their own, with the options.
      private def set_with_options(targets)
        tables = targets.first.is_a?(Array)
        Native::Graphics.set_canvas_with_options([
          targets.map { |target| tables ? fields_of(target) : native(target) },
          depthstencil,
          @options[:depth],
          @options[:stencil],
          @options[:shaderlayer],
        ])
      end

      private def depthstencil
        target = @options[:depthstencil]
        target.is_a?(Array) ? fields_of(target) : native(target)
      end

      # A target of the table of tables, as the engine reads it: the
      # texture's engine object, then the layer, face, and mipmap its
      # trailing Hash names, each nil when it names none.
      private def fields_of(target)
        texture, options = target.is_a?(Array) ? target : [target]
        return [native(texture), nil, nil, nil] unless options.is_a?(Hash)

        [native(texture), options[:layer], options[:face], options[:mipmap]]
      end

      # A target's engine object, or the target as it is, which the engine
      # reads as LÖVE reads its arguments.
      private def native(target)
        target.is_a?(Texture) ? target.__send__(:native) : target
      end
    end
    private_constant :RenderTargets
  end
end
