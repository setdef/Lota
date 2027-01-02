# frozen_string_literal: true

#--
# SPDX-FileCopyrightText: 2026 setdef <kerrick@setdef.com>
# SPDX-License-Identifier: AGPL-3.0-or-later
#++

require_relative "tree_helper"
require_relative "../../tasks/lovetest_image"

# LovetestImage reads PNGs of kinds that Lövetest expects none of, and
# refuses what it can't read. test/native/lovetest_image_test.rb reads
# Lövetest's.
class LovetestImageKindsTest < Minitest::Test
  include TreeHelper

  GREY = 0
  RGB = 2
  GREY_ALPHA = 4

  # The pixels of a PNG with the rows +rows+, each its filter and then its
  # bytes.
  def pixels(rows, width:, depth:, color:, interlace: 0, transparent: nil)
    header = [width, rows.size, depth, color, 0, 0, interlace].pack("NNC5")
    chunks = { "IHDR" => header, "tRNS" => transparent, "IDAT" => Zlib::Deflate.deflate(rows.flatten.pack("C*")) }.compact
    png = LovetestImage::SIGNATURE + chunks.map { |type, data| [data.bytesize, type].pack("Na4") + data + "\0\0\0\0".b }.join
    in_tree do |dir|
      path = File.join(dir, "image.png")
      File.binwrite(path, png)
      return LovetestImage.read(path).pixels
    end
  end

  def test_a_16_bit_sample_keeps_its_high_byte
    assert_equal [[0x12, 0x12, 0x12, 255]], pixels([[0, 0x12, 0x34]], width: 1, depth: 16, color: GREY)
  end

  def test_the_transparent_colour_has_no_alpha
    assert_equal [[7, 7, 7, 0], [8, 8, 8, 255]],
      pixels([[0, 7, 8]], width: 2, depth: 8, color: GREY, transparent: [0, 7].pack("C2"))
    assert_equal [[7, 7, 7, 0]],
      pixels([[0, 7, 0]], width: 1, depth: 16, color: GREY, transparent: [7, 0].pack("C2"))
  end

  def test_grey_with_alpha_has_its_alpha
    assert_equal [[9, 9, 9, 100]], pixels([[0, 9, 100]], width: 1, depth: 8, color: GREY_ALPHA)
  end

  # Each filter adds what it predicts from the bytes around: none, the one
  # to the left, the one above, and the average of both.
  def test_each_filter_is_undone
    rows = [[1, 5, 5], [2, 1, 1], [3, 1, 1], [4, 1, 1]]
    grey = pixels(rows, width: 2, depth: 8, color: GREY).map(&:first)

    assert_equal [5, 10, 6, 11, 4, 8, 5, 9], grey
  end

  def test_what_it_cannot_read_is_refused
    { "is interlaced" => { interlace: 1 }, "has colour type 5" => { color: 5 } }.each do |said, options|
      error = assert_raises(LovetestImage::Error) { pixels([[0, 0]], width: 1, depth: 8, color: GREY, **options) }

      assert_operator error.message, :end_with?, said
    end
    error = assert_raises(LovetestImage::Error) { pixels([[9, 0]], width: 1, depth: 8, color: RGB) }

    assert_equal "unknown PNG filter 9", error.message
  end

  def test_a_file_that_is_no_png_is_refused
    in_tree do |dir|
      path = write(dir, "image.png", "GIF89a")

      assert_equal "#{path} is not a PNG", assert_raises(LovetestImage::Error) { LovetestImage.read(path) }.message
    end
  end
end
