# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

module Lota
  module Math
    class BezierCurve < Object
      # Wraps a BezierCurve the engine made.
      private_class_method def self.from_native(native)
        curve = allocate
        curve.instance_variable_set(:@native, native)
        curve
      end

      def self.new(*coordinates)
        from_native(Native::Math.new_bezier_curve(Math.__send__(:coordinates_of, coordinates)))
      end

      def degree
        @native.degree
      end

      def derivative
        BezierCurve.__send__(:from_native, @native.derivative)
      end

      def control_point(index)
        @native.control_point(index)
      end

      def control_point=(point)
        index, x, y = ArgumentCount.several(point, 3)
        @native.set_control_point(index, x, y)
      end

      def insert_control_point(x, y, index = -1)
        @native.insert_control_point(x, y, index)
      end

      def remove_control_point(index)
        @native.remove_control_point(index)
      end

      def control_point_count
        @native.control_point_count
      end

      def translate(dx, dy)
        @native.translate(dx, dy)
      end

      def rotate(angle, ox = 0, oy = 0)
        @native.rotate(angle, ox, oy)
      end

      def scale(s, ox = 0, oy = 0)
        @native.scale(s, ox, oy)
      end

      def evaluate(t)
        @native.evaluate(t)
      end

      def segment(t1, t2)
        BezierCurve.__send__(:from_native, @native.segment(t1, t2))
      end

      def render(accuracy = 5)
        @native.render(accuracy)
      end

      def render_segment(start, stop, accuracy = 5)
        @native.render_segment(start, stop, accuracy)
      end
    end
  end
end
