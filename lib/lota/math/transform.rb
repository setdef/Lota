# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Math
    class Transform < Object
      # Wraps a Transform the engine made.
      private_class_method def self.from_native(native)
        transform = allocate
        transform.instance_variable_set(:@native, native)
        transform
      end

      def self.new(x = nil, y = nil, angle = nil, sx = nil, sy = nil, ox = nil, oy = nil, kx = nil, ky = nil)
        ArgumentCount.none_after(1, [y, angle, sx, sy, ox, oy, kx, ky].all?(&:nil?)) if x.nil?
        from_native(Native::Math.new_transform(x, y, angle || 0, sx || 1, sy, ox || 0, oy || 0, kx || 0, ky || 0))
      end

      def initialize_copy(source)
        super
        @native = source.native.clone
      end

      def inverse
        Transform.__send__(:from_native, @native.inverse)
      end

      def inverse_of(source)
        @native.inverse_of(Transform.__send__(:native_of, source))
        self
      end

      def apply(other)
        @native.apply(Transform.__send__(:native_of, other))
        self
      end

      def affine2d_transform?
        @native.affine2d_transform?
      end

      def *(other)
        Transform.__send__(:from_native, @native * Transform.__send__(:native_of, other))
      end

      def translate(x, y)
        @native.translate(x, y)
        self
      end

      def rotate(angle)
        @native.rotate(angle)
        self
      end

      def scale(sx, sy = nil)
        @native.scale(sx, sy)
        self
      end

      def shear(kx, ky)
        @native.shear(kx, ky)
        self
      end

      def reset
        @native.reset
        self
      end

      def transformation=(placement)
        x, y, angle, sx, sy, ox, oy, kx, ky = ArgumentCount.written(placement, 0..9)
        @native.set_transformation(x || 0, y || 0, angle || 0, sx || 1, sy, ox || 0, oy || 0, kx || 0, ky || 0)
      end

      def matrix
        @native.matrix
      end

      def matrix=(matrix)
        layout, elements = Transform.__send__(:layout_and_elements, matrix)
        @native.set_matrix(layout, elements)
      end

      def transform_point(x, y)
        @native.transform_point(x, y)
      end

      def inverse_transform_point(x, y)
        @native.inverse_transform_point(x, y)
      end

      # The engine's Transform of +transform+, which must be a Transform,
      # as luax_checktransform checks.
      private_class_method def self.native_of(transform)
        raise TypeError, "wrong argument type #{transform.class} (expected Lota::Math::Transform)" unless transform.is_a?(Transform)

        transform.__send__(:native)
      end

      # The matrix layout's name, or nil for the default, and the sixteen
      # elements of +matrix+, as Transform#matrix= and
      # Lota::Graphics.projection= take them: the layout first, if given,
      # then the elements in turn, in one Array, or in four Arrays of
      # four. A table of tables in LÖVE holds the same elements in the
      # same order (luax_checkmatrix, wrap_Transform.cpp:33-124).
      private_class_method def self.layout_and_elements(matrix)
        values = matrix.is_a?(Array) ? matrix : [matrix]
        layout = values.first if values.first.is_a?(Symbol) || values.first.is_a?(String)
        elements = values.drop(layout.nil? ? 0 : 1).flatten
        [layout && EnumName.of(layout), elements]
      end
    end
  end
end
