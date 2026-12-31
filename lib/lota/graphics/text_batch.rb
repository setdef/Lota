# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Graphics
    class TextBatch < Object
      # Wraps a TextBatch the engine made.
      private_class_method def self.from_native(native)
        batch = allocate
        batch.instance_variable_set(:@native, native)
        batch
      end

      def self.new(font, text = nil)
        raise TypeError, "wrong argument type #{font.class} (expected Lota::Graphics::Font)" unless font.is_a?(Font)

        from_native(Native::Graphics.new_text_batch(font.__send__(:native), text.nil? ? nil : Graphics.__send__(:colored_text, text, "Lota::Graphics::TextBatch.new")))
      end

      def set(text)
        @native.set(Graphics.__send__(:colored_text, text, "Lota::Graphics::TextBatch#set"))
      end

      def setf(text, wraplimit, align)
        @native.setf(wraplimit, EnumName.of(align), -> { Graphics.__send__(:colored_text, text, "Lota::Graphics::TextBatch#setf") })
      end

      def add(text, *placement)
        colored = Graphics.__send__(:colored_text, text, "Lota::Graphics::TextBatch#add")
        transform = placement.first
        if transform.is_a?(Math::Transform)
          ArgumentCount.check(placement.size + 1, 2) if placement.size > 1
          return @native.add_with_transform(colored, transform.native)
        end

        @native.add(colored, Graphics.__send__(:standard_placement, *placement))
      end

      def addf(text, wraplimit, align, *placement)
        colored = Graphics.__send__(:colored_text, text, "Lota::Graphics::TextBatch#addf")
        align = EnumName.of(align)
        transform = placement.first
        if transform.is_a?(Math::Transform)
          ArgumentCount.check(placement.size + 3, 4) if placement.size > 1
          return @native.addf_with_transform(colored, wraplimit, align, transform.native)
        end

        @native.addf(colored, wraplimit, align, Graphics.__send__(:standard_placement, *placement))
      end

      def clear
        @native.clear
      end

      def font=(font)
        raise TypeError, "wrong argument type #{font.class} (expected Lota::Graphics::Font)" unless font.is_a?(Font)

        @native.set_font(font.native)
      end

      def font
        Font.__send__(:from_native, @native.font)
      end

      def width(index = nil)
        @native.width(index || 0)
      end

      def height(index = nil)
        @native.height(index || 0)
      end

      def dimensions(index = nil)
        @native.dimensions(index || 0)
      end
    end
  end
end
